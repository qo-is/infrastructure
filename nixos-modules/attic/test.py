def test(server, serverDomain, subtest):
    with subtest("atticd starts at the first attempt"):
        server.wait_for_unit("multi-user.target")
        server.wait_for_open_port(8080, timeout=30)
        server.succeed('test "$(systemctl show -p NRestarts --value atticd)" = 0')

    with subtest("attic is reachable through nginx"):
        server.wait_for_unit("nginx.service")
        server.succeed(f"curl -sSf -o /dev/null https://{serverDomain}/")
