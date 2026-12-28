{ lib, ... }:
let
  inherit (lib) fileContents;

  dhcpServerIp = "192.168.1.103";
  serverHostKey = fileContents ./test-keys/ssh_host_ed25519_key.pub;

  unlockNode = ip: {
    testing.initrdBackdoor = true;

    qois.initrd-ssh-unlock = {
      enable = true;
      interface = "eth1";
      inherit ip;
      sshPort = 2222;
      sshHostKey = ./test-keys/ssh_host_ed25519_key;
    };

    users.users.test-admin = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      # The module only collects `.keys`, not `.keyFiles`.
      openssh.authorizedKeys.keys = [ (fileContents ./test-keys/id_ed25519.pub) ];
    };
  };
in
{
  args = { inherit dhcpServerIp; };

  # Default `virtualisation.vlans = [ 1 ]` gives every node an "eth1"
  # interface addressed 192.168.1.<nodeNumber> with MAC 52:54:00:12:01:<nodeNumber>;
  # nodes are numbered alphabetically, so client=1, server=2, serverdhcp=3.
  nodes.server = unlockNode "192.168.1.2/24";
  nodes.serverdhcp = unlockNode "dhcp";

  nodes.client = {
    networking.firewall.allowedUDPPorts = [ 67 ];
    services.dnsmasq = {
      enable = true;
      settings = {
        interface = "eth1";
        bind-interfaces = true;
        port = 0;
        dhcp-range = "192.168.1.100,192.168.1.200";
        dhcp-host = "52:54:00:12:01:03,${dhcpServerIp}";
      };
    };

    environment.etc = {
      knownHosts.text = ''
        192.168.1.2 ${serverHostKey}
        ${dhcpServerIp} ${serverHostKey}
      '';
      sshKey = {
        source = ./test-keys/id_ed25519;
        mode = "0600";
      };
    };
  };
}
