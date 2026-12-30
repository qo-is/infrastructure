import json
import re


def headscale_users(server):
    return json.loads(server.succeed("headscale users list --output json")) or []


def oidc_user(server, name):
    matches = [
        user
        for user in headscale_users(server)
        if user["name"] == name and user.get("provider") == "oidc"
    ]
    assert len(matches) == 1, f"expected one oidc user {name}: {matches}"
    return matches[0]


def cookie_value(server, jar, name):
    for line in server.succeed(f"cat {jar}").splitlines():
        fields = line.split("\t")
        if len(fields) == 7 and fields[5] == name:
            return fields[6]
    raise AssertionError(f"expected a {name} cookie in {jar}")


def health_request_remotes(server):
    entries = [
        json.loads(line)
        for line in server.succeed(
            "journalctl -u headscale.service -o cat"
        ).splitlines()
        if line.startswith("{")
    ]
    return {
        entry["remote"]
        for entry in entries
        if entry.get("message") == "http request" and entry.get("path") == "/health"
    }


def test(acme, server, caFile, kanidmDomain, vpnDomain, acmeIp, subtest, **_):
    acme.wait_for_unit("pebble.service")
    server.wait_for_unit("pebble-ca.service")
    server.wait_for_unit("kanidm.service")
    server.wait_for_unit("nginx.service")
    server.wait_for_unit("headscale.service")
    server.wait_for_unit("tailscaled.service")

    with subtest("oauth2-client-provisioned"):
        server.wait_until_succeeds(
            f"curl -sf --cacert {caFile} https://{kanidmDomain}"
            "/oauth2/openid/headscale/.well-known/openid-configuration"
        )

    with subtest("headscale-picks-up-oidc-after-kanidm-outage"):
        server.systemctl("restart headscale.service")
        server.wait_for_unit("headscale.service")
        server.wait_until_succeeds(
            f"curl -sf --cacert {caFile} https://{vpnDomain}/health"
        )

    with subtest("landing-page-redirects-to-docs"):
        response = server.succeed(
            f"curl -s --cacert {caFile} -o /dev/null "
            f"-w '%{{http_code}} %{{redirect_url}}' https://{vpnDomain}/"
        )
        expected = "302 https://docs-ops.qo.is/nixos-modules/vpn-server/index.html"
        assert response == expected, f"expected '{expected}' but got '{response}'"

    with subtest("client-ip-forwarded"):
        spoofed_ip = "203.0.113.7"
        acme.succeed(
            f"curl -4 -sfk -H 'True-Client-IP: {spoofed_ip}' -H 'X-Real-IP: {spoofed_ip}' "
            f"https://{vpnDomain}/health"
        )
        server.wait_until_succeeds(
            f'journalctl -u headscale.service -o cat | grep -cF \'"remote":"{acmeIp}"\''
        )
        remotes = health_request_remotes(server)
        assert acmeIp in remotes, f"expected a /health request from {acmeIp}: {remotes}"
        assert spoofed_ip not in remotes, (
            f"expected {spoofed_ip} to be ignored: {remotes}"
        )

    with subtest("register-redirects-to-kanidm"):
        server.execute(
            f"tailscale up --login-server https://{vpnDomain} "
            ">/tmp/tailscale-up.log 2>&1 &"
        )
        server.wait_until_succeeds("grep -c '/register/' /tmp/tailscale-up.log")
        log = server.succeed("cat /tmp/tailscale-up.log")
        match = re.search(rf"https://{re.escape(vpnDomain)}(:443)?/register/\S+", log)
        assert match, f"expected an auth URL in the tailscale output:\n{log}"
        auth_url = match.group(0)

        redirect = server.succeed(
            f"curl -s --cacert {caFile} -o /dev/null -w '%{{redirect_url}}' {auth_url}"
        )
        assert redirect.startswith(f"https://{kanidmDomain}/ui/oauth2"), (
            f"expected a redirect to the kanidm authorisation endpoint but got '{redirect}'"
        )
        assert "client_id=headscale" in redirect, (
            f"expected client_id=headscale in '{redirect}'"
        )
        assert "code_challenge=" in redirect, (
            f"expected a PKCE code_challenge in '{redirect}'"
        )

    with subtest("login-denied-without-group"):
        server.succeed("kanidm-test-person bob snakeoilBobPassword")
        server.execute(
            f"kanidm-oidc-login {auth_url} bob snakeoilBobPassword $(mktemp)"
        )
        assert "bob" not in [user["name"] for user in headscale_users(server)], (
            "expected bob to be refused"
        )

    with subtest("cli-user-shares-name-with-sso-user"):
        server.succeed("headscale users create alice")

    with subtest("login"):
        server.succeed("kanidm-test-person alice snakeoilAlicePassword vpn-users")
        jar = "/tmp/alice.cookies"
        confirm_url = server.succeed(
            f"kanidm-oidc-login {auth_url} alice snakeoilAlicePassword {jar}"
        ).strip()
        assert re.match(
            rf"https://{re.escape(vpnDomain)}(:443)?/register/confirm/", confirm_url
        ), (
            f"expected to land on the headscale confirmation page but got '{confirm_url}'"
        )

        csrf_token = cookie_value(server, jar, "headscale_register_confirm")
        server.succeed(
            f"curl -sf --cacert {caFile} --cookie {jar} "
            f"--data headscale_register_confirm={csrf_token} {confirm_url}"
        )

        server.wait_until_succeeds(
            'tailscale status --json | grep -c \'"BackendState": "Running"\''
        )
        alice = oidc_user(server, "alice")

        nodes = json.loads(server.succeed("headscale nodes list --output json"))
        assert [node["user"]["id"] for node in nodes] == [alice["id"]], (
            f"expected a single node of the oidc user alice: {nodes}"
        )

    with subtest("restart-with-duplicate-user-name"):
        server.systemctl("restart headscale.service")
        server.wait_for_unit("headscale.service")
        server.wait_until_succeeds(
            f"curl -sf --cacert {caFile} https://{vpnDomain}/health"
        )
