import json


def test(acme, server, caFile, grafanaDomain, kanidmDomain, subtest, **_):
    origin = f"https://{grafanaDomain}"
    curl = f"curl -s --cacert {caFile}"
    status = f"{curl} -o /dev/null -w '%{{http_code}}'"
    # Bypasses nginx, because the proxy does not let basic auth through.
    admin_api = (
        f"curl -sf --user testadmin:snakeoilpwd -H 'Host: {grafanaDomain}' "
        "-H 'Content-Type: application/json'"
    )
    local = "http://127.0.0.1:3000"

    acme.wait_for_unit("pebble.service")
    server.wait_for_unit("pebble-ca.service")
    server.wait_for_unit("kanidm.service")
    server.wait_for_unit("grafana.service")
    server.wait_for_unit("nginx.service")
    server.wait_for_unit("oauth2-proxy-grafana-proxy.service")
    server.wait_for_open_port(3000)
    server.wait_for_open_port(4182)

    with subtest("oauth2-client-provisioned"):
        server.wait_until_succeeds(
            f"curl -sf --cacert {caFile} https://{kanidmDomain}"
            "/oauth2/openid/grafana/.well-known/openid-configuration"
        )

    with subtest("unauthenticated-redirect"):
        for path in ["/", "/login", "/login/generic_oauth", "/api/org", "/apis/"]:
            redirect_url = f"{curl} -o /dev/null -w '%{{redirect_url}}' {origin}{path}"
            server.wait_until_succeeds(f"{redirect_url} | grep -c oauth2/start")
            redirect = server.succeed(redirect_url)
            assert redirect.startswith(f"{origin}/oauth2/start"), (
                f"expected {path} to redirect to oauth2-proxy but got '{redirect}'"
            )

    with subtest("health-check-public"):
        server.succeed(
            f'{curl} -f {origin}/api/health | grep -cE \'"database": *"ok"\''
        )

    with subtest("login"):
        server.succeed("kanidm-test-person alice snakeoilAlicePassword sysadmin")
        landed = server.succeed(
            f"kanidm-oidc-login {origin}/ "
            "alice snakeoilAlicePassword /tmp/alice.cookies"
        ).strip()
        assert landed.startswith(f"{origin}/"), (
            f"expected to land on grafana but got '{landed}'"
        )
        assert "/login" not in landed, f"expected to be logged in but got '{landed}'"

        user = json.loads(
            server.succeed(f"{curl} -f --cookie /tmp/alice.cookies {origin}/api/user")
        )
        assert user["login"] == "alice", f"expected alice to be logged in: {user}"
        assert user["isGrafanaAdmin"], f"expected alice to be a grafana admin: {user}"

    with subtest("grafana-oauth-redirect"):
        redirect = server.succeed(
            f"{curl} --cookie /tmp/alice.cookies -o /dev/null -w '%{{redirect_url}}' "
            f"{origin}/login/generic_oauth"
        )
        assert redirect.startswith(f"https://{kanidmDomain}/ui/oauth2"), (
            f"expected a redirect to the kanidm authorisation endpoint but got '{redirect}'"
        )
        assert "client_id=grafana" in redirect, (
            f"expected client_id=grafana in '{redirect}'"
        )
        assert "code_challenge=" in redirect, (
            f"expected a PKCE code_challenge in '{redirect}'"
        )

    with subtest("local-login-form"):
        # Without the proxy, because its login also logs in to grafana.
        local_status = (
            f"curl -s -o /dev/null -w '%{{http_code}}' -H 'Host: {grafanaDomain}'"
        )
        code = server.succeed(f"{local_status} {local}/login")
        assert code == "307", f"expected an automatic login but got {code}"
        code = server.succeed(f"{local_status} '{local}/login?disableAutoLogin'")
        assert code == "200", f"expected the login form but got {code}"

    with subtest("service-account-token"):
        account = json.loads(
            server.succeed(
                f"{admin_api} {local}/api/serviceaccounts "
                """--data '{"name": "test", "role": "Viewer"}'"""
            )
        )
        token = json.loads(
            server.succeed(
                f"{admin_api} {local}/api/serviceaccounts/{account['id']}/tokens "
                """--data '{"name": "test"}'"""
            )
        )["key"]
        server.succeed(f"{curl} -f -H 'Authorization: Bearer {token}' {origin}/api/org")

        code = server.succeed(
            f"{status} -H 'Authorization: Bearer glsa_invalid' {origin}/api/org"
        )
        assert code == "401", f"expected grafana to reject the token but got {code}"

        for path in ["/login", "/api/../login", "/api/..%2flogin"]:
            code = server.succeed(
                f"{status} --path-as-is -H 'Authorization: Bearer {token}' {origin}{path}"
            )
            assert code == "307", f"expected {path} to stay protected but got {code}"

    with subtest("basic-auth-denied"):
        code = server.succeed(f"{status} --user testadmin:snakeoilpwd {origin}/api/org")
        assert code == "307", f"expected basic auth to be denied but got {code}"

    with subtest("non-member-denied"):
        server.succeed("kanidm-test-person bob snakeoilBobPassword")
        server.execute(
            f"kanidm-oidc-login {origin}/ bob snakeoilBobPassword /tmp/bob.cookies"
        )
        code = server.succeed(f"{status} --cookie /tmp/bob.cookies {origin}/login")
        assert code == "307", f"expected bob to be denied but got {code}"
