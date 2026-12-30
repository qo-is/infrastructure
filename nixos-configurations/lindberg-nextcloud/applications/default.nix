{ pkgs, ... }:
{
  qois.nginx.behindLoadbalancer = true;
  qois.postgresql.package = pkgs.postgresql_19;
  qois.postgresql.upgradeFrom = pkgs.postgresql_18;

  qois.cloud = {
    enable = true;
    package = pkgs.nextcloud35;
  };
  qois.kanidm-nextcloud.enable = true;
}
