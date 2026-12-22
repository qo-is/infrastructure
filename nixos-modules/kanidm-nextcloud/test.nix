{ pkgs, lib, ... }:
{ config, ... }:
let
  inherit (lib) getExe;
  inherit (config.kanidmFixture) caDomain caFile;
  cloudDomain = "cloud.${caDomain}";
  adminPass = "snakeoilAdminPass";
in
{
  imports = [ ../kanidm-relying-party/test-fixture.nix ];

  kanidmFixture = {
    oauth2Secrets.nextcloud = "snakeoilOauth2Secret";
    secrets.nextcloud.admin = adminPass;
  };

  args = { inherit cloudDomain adminPass; };

  nodes.server =
    { config, ... }:
    {
      virtualisation.memorySize = 3072;
      virtualisation.cores = 2;

      qois.cloud = {
        enable = true;
        domain = cloudDomain;
        package = pkgs.nextcloud35;
      };
      qois.postgresql.package = pkgs.postgresql;

      qois.kanidm-nextcloud = {
        enable = true;
        groups = [ "choir" ];
      };

      # kanidm runs on the same node, so its domain resolves to a local address.
      services.nextcloud.settings.allow_local_remote_servers = true;

      # Nextcloud's HTTP client only trusts its bundled CA list and imported certificates.
      systemd.services.nextcloud-kanidm-provider = {
        after = [ "pebble-ca.service" ];
        wants = [ "pebble-ca.service" ];
        preStart = "${getExe config.services.nextcloud.occ} security:certificates:import ${caFile}";
      };
    };
}
