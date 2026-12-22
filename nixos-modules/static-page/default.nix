{
  config,
  lib,
  ...
}:
let
  inherit (lib)
    attrValues
    concatMapAttrs
    flatten
    getAttr
    head
    mapAttrs
    filterAttrs
    mapAttrs'
    mapAttrsToList
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    nameValuePair
    pipe
    replaceStrings
    tail
    types
    ;

  ssoType = types.submodule {
    options = {
      group = mkOption {
        type = types.str;
        description = "kanidm group whose members may view the page. It is provisioned.";
      };

      port = mkOption {
        type = types.port;
        description = "Loopback port of the page's oauth2-proxy instance.";
      };

      imageFile = mkOption {
        type = types.nullOr types.path;
        default = ./sso-icon.svg;
        description = "Icon of the page in the kanidm apps listing, or kanidm's default if null.";
      };
    };
  };

  cfg = config.qois.static-page;
in
{
  imports = [ ./default-pages.nix ];

  options.qois.static-page =
    let
      pageType =
        { name, config, ... }:
        {
          options = {
            domain = mkOption {
              type = types.str;
              default = name;
              description = ''
                Primary domain, under which the site is served.
                Only ASCII Domains are supported at this time.
                Note that changing this changes the default id.
              '';
            };

            id = mkOption {
              type = types.str;
              default = config.domain;
              defaultText = "domain";
              description = ''
                Short identifier of the page, naming its ssh user "nginx-$id" (at most 31 characters),
                its vhost root /var/lib/nginx-$id/.local/state/nix/profiles/webroot
                and its kanidm-oauth2-proxy instance (dots replaced by dashes).
              '';
            };

            domainAliases = mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "Domain aliases which are forwarded to the primary domain";
            };

            authorizedKeys = mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "SSH keys for deployment";
            };

            sso = mkOption {
              type = types.nullOr ssoType;
              default = null;
              description = "Restricts the page to a kanidm group, or leaves it public if null.";
            };
          };
        }

      ;
    in
    {
      enable = mkEnableOption "Enable static-page hosting";
      pages = mkOption {
        type = types.attrsOf (types.submodule (pageType));
      };
    };

  config = mkMerge [
    {
      qois.kanidm-oauth2-proxy = pipe cfg.pages [
        (filterAttrs (_name: page: page.sso != null))
        (mapAttrs' (
          _name:
          {
            id,
            domain,
            sso,
            ...
          }:
          nameValuePair (replaceStrings [ "." ] [ "-" ] id) {
            enable = true;
            inherit domain;
            inherit (sso) port imageFile;
            displayName = domain;
            roles.${sso.group} = [ sso.group ];
            allowedGroups = [ sso.group ];
            consumer.enable = cfg.enable;
          }
        ))
      ];
    }

    (mkIf cfg.enable (
      let
        pageConfigs = concatMapAttrs (
          _name: page:
          let
            user = "${config.services.nginx.user}-${page.id}";
            home = "/var/lib/${user}";
          in
          {
            "${page.domain}" = page // {
              inherit home;
              inherit user;
              root = "${home}/.local/state/nix/profiles/webroot";
            };
          }
        ) cfg.pages;

      in
      {
        networking.hosts."127.0.0.1" = pipe pageConfigs [
          attrValues
          (map (page: [ page.domain ] ++ page.domainAliases))
          flatten
        ];

        users = {
          groups = concatMapAttrs (
            _name:
            { user, ... }:
            {
              "${user}" = { };
            }
          ) pageConfigs;
          users = {
            ${config.services.nginx.user}.extraGroups = mapAttrsToList (_domain: getAttr "user") pageConfigs;
          }
          // (concatMapAttrs (
            _name:
            {
              user,
              home,
              authorizedKeys,
              ...
            }:
            {
              ${user} = {
                inherit home;
                isSystemUser = true;
                useDefaultShell = true;
                homeMode = "750";
                createHome = true;
                group = user;
                openssh.authorizedKeys.keys = authorizedKeys;
              };
            }
          ) pageConfigs);
        };

        qois.telegraf.serviceInputs.x509_cert = [
          {
            sources = pipe cfg.pages [
              attrValues
              (map (page: [ "https://${page.domain}:443" ] ++ map (d: "https://${d}:443") page.domainAliases))
              flatten
            ];
          }
        ];

        services.nginx = {
          enable = true;
          virtualHosts =
            let
              defaultVhostConfig = {
                enableACME = true;
                forceSSL = true;
              };
              mkVhost =
                { root, ... }:
                defaultVhostConfig
                // {
                  inherit root;
                };
              mkAliasVhost =
                { domainAliases, domain, ... }:
                if (domainAliases == [ ]) then
                  { }
                else
                  {
                    "${head domainAliases}" = defaultVhostConfig // {
                      serverAliases = tail domainAliases;
                      globalRedirect = domain;
                    };
                  };
              aliasVhosts = concatMapAttrs (_name: mkAliasVhost) pageConfigs;

            in
            aliasVhosts // (mapAttrs (_name: mkVhost) pageConfigs);
        };
      }
    ))
  ];
}
