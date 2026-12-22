{ ... }:
{ config, lib, ... }:
let
  inherit (lib) mkForce;

  vpnDomain = "vpn.${config.kanidmFixture.caDomain}";
in
{
  imports = [ ../kanidm-relying-party/test-fixture.nix ];

  kanidmFixture = {
    oauth2Secrets.headscale = "snakeoilOauth2Secret";
    # Headscale talks to kanidm, tailscaled to headscale.
    pebbleCaClients = [
      "headscale"
      "tailscaled"
    ];
  };

  args = { inherit vpnDomain; };

  nodes.server = {
    qois.kanidm-headscale.enable = true;

    qois.vpn-server = {
      enable = true;
      domain = vpnDomain;
    };
    # Not behind a loadbalancer; the vpn-server ports would collide with kanidm's.
    services.nginx = {
      defaultSSLListenPort = mkForce 443;
      defaultHTTPListenPort = mkForce 80;
    };

    # Offline VM: serve DERP from headscale instead of fetching the public map.
    services.headscale.settings.derp = {
      server = {
        enabled = true;
        region_id = 999;
        stun_listen_addr = "0.0.0.0:3478";
      };
      urls = mkForce [ ];
    };

    services.tailscale.enable = true;
  };
}
