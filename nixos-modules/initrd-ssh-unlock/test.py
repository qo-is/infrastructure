start_all()  # noqa: F821


def test(subtest, client, server, serverdhcp, dhcpServerIp, passphrase):
    # Format first: the initrd waits only a limited time for the labelled disk.
    serverdhcp.wait_until_succeeds("test -b /dev/vdb")
    serverdhcp.succeed(
        f"echo -n {passphrase} | cryptsetup luksFormat -q --iter-time=1 --label cryptdata /dev/vdb -"
    )

    client.wait_for_unit("network.target")
    client.wait_for_unit("dnsmasq.service")

    def check_unlock(machine, ip):
        def ssh_is_up(_) -> bool:
            status, _ = client.execute(f"nc -z {ip} 2222")
            return status == 0

        with client.nested(f"waiting for initrd SSH server on {ip} to come up"):
            retry(ssh_is_up)  # noqa: F821

        ssh_cmd = (
            "ssh -i /etc/sshKey -o UserKnownHostsFile=/etc/knownHosts "
            "-o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "
            f"-p 2222 root@{ip}"
        )

        output = client.succeed(f"timeout 30 {ssh_cmd} 'echo should-not-print'")
        assert "should-not-print" not in output, (
            "command= restriction on the authorized key was not enforced"
        )

        machine.switch_root()
        machine.wait_for_unit("multi-user.target")

    with subtest(
        "static ip: authorized key is forced to run systemctl default, not arbitrary commands"
    ):
        check_unlock(server, "192.168.1.2")

    with subtest("dhcp: qois-disk-unlock unlocks the disk"):
        serverdhcp.wait_until_succeeds("ls /run/systemd/ask-password/ask.*")
        client.wait_for_open_port(2222, dhcpServerIp)
        # qois-disk-unlock must run inside a git repository.
        client.succeed(
            "git init /root/repo && cd /root/repo && qois-disk-unlock lindberg"
        )
        serverdhcp.succeed("test -e /dev/mapper/cryptdata")

    with subtest("dhcp: initrd acquires a lease and serves SSH"):
        check_unlock(serverdhcp, dhcpServerIp)
