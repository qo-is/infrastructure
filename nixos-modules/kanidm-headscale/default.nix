{
  config,
  lib,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    ;
  inherit (lib.types) str;

  cfg = config.qois.kanidm-headscale;
  party = config.qois.kanidm-relying-party.headscale;
  kanidm = config.qois.kanidm;
  vpn = config.qois.vpn-server;
  headscale = config.services.headscale;

  accessGroup = "vpn-users";
in
{
  options.qois.kanidm-headscale = {
    enable = mkEnableOption "VPN single sign-on through kanidm";

    consumerHost = mkOption {
      type = str;
      default = config.networking.hostName;
      defaultText = "config.networking.hostName";
      description = "Name of the host running the VPN server. Set it on the host running kanidm.";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      qois.kanidm-relying-party.headscale = {
        enable = true;
        inherit (cfg) consumerHost;
        displayName = "VPN";
        imageFile = "${headscale.package.src}/docs/assets/logo/headscale3-dots.svg";
        originUrl = "https://${vpn.domain}/oidc/callback";
        originLanding = "https://${vpn.domain}/";
        roles = {
          sysadmin = [ accessGroup ];
          ${accessGroup} = [ accessGroup ];
        };
        consumer = {
          inherit (vpn) enable;
          unit = "headscale";
          inherit (headscale) user group;
        };
      };
    }

    (mkIf vpn.enable {
      services.headscale.settings.oidc = {
        issuer = "https://${kanidm.domain}/oauth2/openid/${party.clientId}";
        client_id = party.clientId;
        client_secret_path = party.secretFiles.consumer;
        scope = party.scopes;
        pkce = {
          enabled = true;
          method = "S256";
        };
        allowed_groups = [ accessGroup ];
        # The VPN is the admin access path; keep it up with pre-auth keys if kanidm is down.
        only_start_if_oidc_is_available = false;
      };

      systemd.services.headscale = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
      };
    })
  ]);
}
