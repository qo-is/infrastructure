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
    optionalAttrs
    ;

  cfg = config.qois.kanidm-prometheus;
  prometheus = config.services.prometheus;
  inherit (config.qois.prometheus) domain;
  accessRole = "PrometheusAdmin";

  # Not `proxyPass`: with proxyResolveWhileRunning it reads $nix_proxy_target, which the
  # auth_request subrequest to /oauth2/auth overwrites with the oauth2-proxy URL.
  proxyTo = port: "proxy_pass http://127.0.0.1:${toString port};";
in
{
  options.qois.kanidm-prometheus.enable = mkEnableOption "the prometheus and alertmanager web UIs behind kanidm single sign-on";

  config = mkIf cfg.enable (mkMerge [
    {
      qois.kanidm-oauth2-proxy.prometheus = {
        enable = true;
        inherit domain;
        port = 4180;
        displayName = "Prometheus";
        imageFile = "${prometheus.package.src}/documentation/images/prometheus-logo.svg";
        roles.sysadmin = [ accessRole ];
        allowedGroups = [ accessRole ];
        consumer.enable = prometheus.enable;
      };
    }

    (mkIf prometheus.enable {
      services.nginx = {
        enable = true;
        virtualHosts.${domain} = {
          forceSSL = true;
          enableACME = true;
          locations = {
            "/".extraConfig = proxyTo prometheus.port;
          }
          // optionalAttrs prometheus.alertmanager.enable {
            "${config.qois.alertmanager.routePrefix}/".extraConfig = proxyTo prometheus.alertmanager.port;
          };
        };
      };

      qois.telegraf.serviceInputs.x509_cert = [
        { sources = [ "https://${domain}:443" ]; }
      ];
    })
  ]);
}
