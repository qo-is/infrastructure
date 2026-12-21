{ ... }:
{ config, lib, ... }:
let
  inherit (lib) genAttrs substring;

  sites = [
    "alpha"
    "beta"
  ];
  domainOf = site: "${site}.${config.kanidmFixture.caDomain}";
in
{
  imports = [ ../kanidm-relying-party/test-fixture.nix ];

  kanidmFixture = {
    oauth2Secrets = genAttrs sites (site: "snakeoil-${site}-oauth2-secret");
    secrets.oauth2-proxy = genAttrs sites (site: {
      cookie-secret = substring 0 32 "snakeoil-${site}-cookie-secret-0123456789";
    });
    # oauth2-proxy fetches kanidm's discovery document.
    pebbleCaClients = map (site: "oauth2-proxy-${site}") sites;
  };

  args = {
    alphaDomain = domainOf "alpha";
    betaDomain = domainOf "beta";
  };

  nodes.server =
    { pkgs, lib, ... }:
    let
      inherit (lib) imap0 listToAttrs nameValuePair;
      inherit (pkgs) writeTextDir;
    in
    {
      qois.kanidm-oauth2-proxy = listToAttrs (
        imap0 (
          index: site:
          nameValuePair site {
            enable = true;
            domain = domainOf site;
            port = 4180 + index;
            displayName = site;
            roles."${site}-users" = [ "${site}-user" ];
            allowedGroups = [ "${site}-user" ];
          }
        ) sites
      );

      services.nginx.virtualHosts = listToAttrs (
        map (
          site:
          nameValuePair (domainOf site) {
            forceSSL = true;
            enableACME = true;
            root = writeTextDir "index.html" "Welcome to ${site}";
          }
        ) sites
      );
    };
}
