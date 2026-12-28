def test(server, defaultUuid, nix0Uuid, subtest):
    server.wait_for_unit("forgejo.service")

    with subtest("forgejo registers the runners from their pre-shared secrets"):
        server.wait_for_unit("forgejo-register-runners.service")

    with subtest("runners derive their uuid from the secret"):
        for instance, uuid in [("default", defaultUuid), ("nix0", nix0Uuid)]:
            server.wait_for_unit(f"forgejo-runner-{instance}.service")
            server.succeed(
                f"grep -c '{uuid}' /var/lib/private/forgejo-runner/{instance}/config.yaml"
            )

    with subtest("runners connect to forgejo"):
        server.wait_until_succeeds(
            'test "$(runuser -u postgres -- psql -d forgejo -tAc '
            "'select name from action_runner where last_online > 0 order by name')\" "
            "= \"$(printf 'server-default\\nserver-nix0')\"",
            timeout=120,
        )
