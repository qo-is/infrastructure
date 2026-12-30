{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkIf mkMerge;

  cfg = config.qois.kanidm-grafana;
  party = config.qois.kanidm-relying-party.grafana;
  grafana = config.qois.grafana;
  accessRole = "GrafanaAccess";

  proxied = {
    proxyPass = "http://${grafana.bind_ip}:${toString grafana.port}";
    proxyWebsockets = true;
  };
in
{
  config = mkIf cfg.enable (mkMerge [
    {
      qois.kanidm-oauth2-proxy.grafana-proxy = {
        enable = true;
        inherit (grafana) domain;
        port = 4182;
        displayName = "Grafana (Proxy)";
        inherit (party) imageFile;
        # Everyone who may log in to grafana may pass the proxy.
        roles."${party.clientId}.access" = [ accessRole ];
        allowedGroups = [ accessRole ];
        consumer.enable = grafana.enable;
      };
    }

    (mkIf grafana.enable {
      services.nginx.virtualHosts.${grafana.domain}.locations = {
        # Used by the blackbox monitoring.
        "= /api/health" = proxied // {
          extraConfig = "auth_request off;";
        };
      };
    })
  ]);
}
