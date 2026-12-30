{ pkgs, ... }:
{

  imports = [ ];

  qois.nginx.behindLoadbalancer = true;
  qois.vault.enable = true;
  qois.git = {
    enable = true;
    actionsRunners.lindberg-build = [
      "default"
      "nix0"
      "nix1"
      "nix2"
    ];
  };
  qois.kanidm.enable = true;
  qois.kanidm.package = pkgs.kanidmWithSecretProvisioning_1_12;
  qois.kanidm-grafana.enable = true;
  qois.kanidm-forgejo.enable = true;
  qois.kanidm-prometheus.enable = true;
  qois.kanidm-nextcloud = {
    enable = true;
    consumerHost = "lindberg-nextcloud";
  };
  qois.kanidm-headscale = {
    enable = true;
    consumerHost = "cyprianspitz";
  };
  qois.static-page.enable = true;
  qois.postgresql.package = pkgs.postgresql_19;
  qois.postgresql.upgradeFrom = pkgs.postgresql_18;

  qois.prometheus.enable = true;
  qois.grafana.enable = true;
  qois.loki.enable = true;
  qois.alertmanager.enable = true;

}
