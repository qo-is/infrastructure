{ pkgs, ... }:
{
  qois.nginx.behindLoadbalancer = true;
  qois.postgresql.package = pkgs.postgresql_18;

  qois.cloud = {
    enable = true;
    package = pkgs.nextcloud35;
  };
  qois.kanidm-nextcloud.enable = true;
}
