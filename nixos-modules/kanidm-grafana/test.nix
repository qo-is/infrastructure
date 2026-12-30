{ pkgs, ... }:
{ config, ... }:
let
  grafanaDomain = "monitoring.${config.kanidmFixture.caDomain}";
in
{
  imports = [ ../kanidm-relying-party/test-fixture.nix ];

  kanidmFixture = {
    oauth2Secrets = {
      grafana = "snakeoilOauth2Secret";
      grafana-proxy = "snakeoilProxyOauth2Secret";
    };
    secrets = {
      grafana = {
        admin = {
          user = "testadmin";
          password = "snakeoilpwd";
        };
        secret_key = "snakeoil-test-secret-key";
      };
      oauth2-proxy.grafana-proxy.cookie-secret = "snakeoilCookieSecret0123456789ab";
    };
    # Grafana exchanges the code with kanidm, oauth2-proxy fetches its discovery document.
    pebbleCaClients = [
      "grafana"
      "oauth2-proxy-grafana-proxy"
    ];
  };

  args = { inherit grafanaDomain; };

  nodes.server = {
    qois.kanidm-grafana.enable = true;

    qois.grafana = {
      enable = true;
      domain = grafanaDomain;
    };
    qois.postgresql.package = pkgs.postgresql;
  };
}
