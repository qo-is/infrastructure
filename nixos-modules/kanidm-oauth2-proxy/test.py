def test(acme, server, caFile, alphaDomain, betaDomain, subtest, **_):
    alpha = f"https://{alphaDomain}"
    beta = f"https://{betaDomain}"
    curl = f"curl -s --cacert {caFile}"

    acme.wait_for_unit("pebble.service")
    server.wait_for_unit("pebble-ca.service")
    server.wait_for_unit("kanidm.service")
    server.wait_for_unit("nginx.service")
    for site, port in [("alpha", 4180), ("beta", 4181)]:
        server.wait_for_unit(f"oauth2-proxy-{site}.service")
        server.wait_for_open_port(port)

    with subtest("unauthenticated-redirect"):
        for origin in [alpha, beta]:
            redirect_url = f"{curl} -o /dev/null -w '%{{redirect_url}}' {origin}/"
            server.wait_until_succeeds(f"{redirect_url} | grep -c oauth2/start")
            redirect = server.succeed(redirect_url)
            assert redirect.startswith(f"{origin}/oauth2/start"), (
                f"expected a redirect to the oauth2-proxy of {origin} but got '{redirect}'"
            )

    with subtest("member-login"):
        server.succeed("kanidm-test-person alice snakeoilAlicePassword alpha-users")
        landed = server.succeed(
            f"kanidm-oidc-login {alpha}/ alice snakeoilAlicePassword /tmp/alice.cookies"
        ).strip()
        assert landed == f"{alpha}/", f"expected to land on alpha but got '{landed}'"
        page = server.succeed(f"{curl} -f --cookie /tmp/alice.cookies {alpha}/")
        assert page == "Welcome to alpha", f"expected the alpha page but got '{page}'"

    with subtest("non-member-denied"):
        cookies = "/tmp/alice-beta.cookies"
        landed = server.succeed(
            f"kanidm-oidc-login {beta}/ alice snakeoilAlicePassword {cookies}"
        ).strip()
        assert not landed.startswith(beta), (
            f"expected kanidm to deny beta but got '{landed}'"
        )
        server.fail(f"{curl} -f --cookie {cookies} {beta}/ | grep -c 'Welcome to beta'")
