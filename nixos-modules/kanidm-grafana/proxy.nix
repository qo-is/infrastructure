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

  tokenAuthPath = "/oauth2/auth-or-token";
  proxied = {
    proxyPass = "http://${grafana.bind_ip}:${toString grafana.port}";
    proxyWebsockets = true;
  };
  api = proxied // {
    extraConfig = "auth_request ${tokenAuthPath};";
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
        # API clients cannot log in interactively. Requests with a service account token skip
        # the proxy, and grafana verifies the token. The login form stays protected.
        "/api/" = api;
        "/apis/" = api;
        "= ${tokenAuthPath}".extraConfig = ''
          internal;
          if ($http_authorization ~ "^Bearer glsa_") {
            return 204;
          }
          rewrite ^ /oauth2/auth last;
        '';

        # Used by the blackbox monitoring.
        "= /api/health" = proxied // {
          extraConfig = "auth_request off;";
        };
      };
    })
  ]);
}
