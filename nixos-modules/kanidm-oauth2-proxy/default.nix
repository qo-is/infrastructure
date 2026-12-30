{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    concatMapStringsSep
    concatStringsSep
    escapeURL
    filterAttrs
    getExe
    length
    mapAttrs
    mapAttrs'
    mapAttrsToList
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    nameValuePair
    optionals
    unique
    ;
  inherit (lib.types)
    attrsOf
    bool
    listOf
    nullOr
    path
    port
    str
    submodule
    ;
  inherit (pkgs) oauth2-proxy;

  cfg = config.qois.kanidm-oauth2-proxy;
  kanidm = config.qois.kanidm;
  parties = config.qois.kanidm-relying-party;
  toml = pkgs.formats.toml { };

  user = "oauth2-proxy";
  loopback = "127.0.0.1";

  enabledInstances = filterAttrs (_name: instance: instance.enable) cfg;
  consumingInstances = filterAttrs (_name: instance: instance.consumer.enable) enabledInstances;

  unitName = name: "oauth2-proxy-${name}";
  proxyAddress = instance: "http://${loopback}:${toString instance.port}";

  settingsFile =
    name: instance:
    let
      party = parties.${name};
    in
    toml.generate "${unitName name}.toml" {
      provider = "oidc";
      oidc_issuer_url = "https://${kanidm.domain}/oauth2/openid/${party.clientId}";
      client_id = party.clientId;
      redirect_url = "https://${instance.domain}/oauth2/callback";
      scope = concatStringsSep " " party.scopes;
      code_challenge_method = "S256";
      approval_prompt = "auto";
      email_domains = [ "*" ];
      http_address = "${loopback}:${toString instance.port}";
      reverse_proxy = true;
      trusted_proxy_ips = [
        "${loopback}/32"
        "::1/128"
      ];
      whitelist_domains = [ instance.domain ];
      cookie_expire = "24h";
      cookie_samesite = "lax";
    };

  service = name: instance: {
    description = "OAuth2 Proxy for ${instance.domain}";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ] ++ optionals kanidm.enable [ "kanidm.service" ];
    after = [
      "network-online.target"
      "nginx.service"
    ]
    ++ optionals kanidm.enable [ "kanidm.service" ];
    # OIDC discovery fails until kanidm and nginx serve the issuer.
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig = {
      User = user;
      Group = user;
      Restart = "always";
      RestartSec = "5s";
      LoadCredential = [
        "client-secret:${parties.${name}.secretFiles.consumer}"
        "cookie-secret:${config.sops.secrets.${instance.cookieSecretKey}.path}"
      ];
      ExecStart = concatStringsSep " " [
        (getExe oauth2-proxy)
        "--config=${settingsFile name instance}"
        "--client-secret-file=%d/client-secret"
        "--cookie-secret-file=%d/cookie-secret"
      ];
    };
  };

  # nginx cannot pass query arguments to auth_request, so the location carries them.
  authQuery = instance: "allowed_groups=${concatMapStringsSep "," escapeURL instance.allowedGroups}";

  virtualHost = instance: {
    locations = {
      "/oauth2/" = {
        proxyPass = proxyAddress instance;
        extraConfig = ''
          auth_request off;
          proxy_set_header X-Scheme                $scheme;
          proxy_set_header X-Auth-Request-Redirect $scheme://$host$request_uri;
        '';
      };
      "= /oauth2/auth" = {
        proxyPass = "${proxyAddress instance}/oauth2/auth?${authQuery instance}";
        extraConfig = ''
          auth_request off;
          proxy_set_header X-Scheme       $scheme;
          proxy_set_header Content-Length "";
          proxy_pass_request_body         off;
        '';
      };
      "@redirectToOauth2ProxyLogin" = {
        return = "307 https://${instance.domain}/oauth2/start?rd=$scheme://$host$request_uri";
        extraConfig = "auth_request off;";
      };
    };
    extraConfig = ''
      auth_request /oauth2/auth;
      error_page 401 = @redirectToOauth2ProxyLogin;
    '';
  };
in
{
  options.qois.kanidm-oauth2-proxy = mkOption {
    default = { };
    description = ''
      nginx virtual hosts behind kanidm single sign-on, each through its own oauth2-proxy
      instance and kanidm OAuth2 client. Declare an entry on the host running kanidm and on the
      host serving the virtual host. The virtual host's content is configured elsewhere.
    '';
    type = attrsOf (
      submodule (
        { name, ... }:
        {
          options = {
            enable = mkEnableOption "single sign-on for the ${name} virtual host";

            domain = mkOption {
              type = str;
              description = "Name of the nginx virtual host to protect.";
            };

            port = mkOption {
              type = port;
              description = "Loopback port of this oauth2-proxy instance. Must be unique per host.";
            };

            displayName = mkOption {
              type = str;
              description = "Name of the application as shown in the kanidm apps listing.";
            };

            imageFile = mkOption {
              type = nullOr path;
              default = null;
              description = "Icon of the application in the kanidm apps listing, or kanidm's default if null.";
            };

            roles = mkOption {
              type = attrsOf (listOf str);
              description = ''
                Maps a kanidm group name to the values its members receive through the
                `groups` claim. The groups are provisioned and granted access to the client.
              '';
            };

            allowedGroups = mkOption {
              type = listOf str;
              description = "Values of the `groups` claim that grant access to the virtual host.";
            };

            cookieSecretKey = mkOption {
              type = str;
              internal = true;
              readOnly = true;
              default = "oauth2-proxy/${name}/cookie-secret";
              description = "Key of the cookie secret in the host's sops file.";
            };

            consumer.enable = mkOption {
              type = bool;
              default = true;
              description = "Whether this host serves the virtual host and runs the oauth2-proxy.";
            };
          };
        }
      )
    );
  };

  config = mkMerge [
    {
      qois.kanidm-relying-party = mapAttrs (name: instance: {
        enable = true;
        inherit (instance) displayName imageFile roles;
        originUrl = "https://${instance.domain}/oauth2/callback";
        originLanding = "https://${instance.domain}/";
        consumer = {
          inherit (instance.consumer) enable;
          unit = unitName name;
          inherit user;
          group = user;
        };
      }) enabledInstances;
    }

    (mkIf (consumingInstances != { }) {
      assertions =
        let
          ports = mapAttrsToList (_name: instance: instance.port) consumingInstances;
        in
        [
          {
            assertion = length ports == length (unique ports);
            message = "qois.kanidm-oauth2-proxy instances must use distinct ports.";
          }
          {
            # With this option, nginx keeps the target of each location in $nix_proxy_target.
            # The auth_request subrequest shares this variable with the protected location and
            # overwrites it, so nginx sends the request to oauth2-proxy.
            assertion = !config.services.nginx.proxyResolveWhileRunning;
            message = "qois.kanidm-oauth2-proxy does not work with services.nginx.proxyResolveWhileRunning.";
          }
        ];

      users.users.${user} = {
        description = "OAuth2 Proxy";
        isSystemUser = true;
        group = user;
      };
      users.groups.${user} = { };

      systemd.services = mapAttrs' (
        name: instance: nameValuePair (unitName name) (service name instance)
      ) consumingInstances;

      sops.secrets = mapAttrs' (
        name: instance:
        nameValuePair instance.cookieSecretKey {
          owner = user;
          group = user;
          restartUnits = [ "${unitName name}.service" ];
        }
      ) consumingInstances;

      networking.hosts.${loopback} = mapAttrsToList (_name: instance: instance.domain) consumingInstances;

      services.nginx.virtualHosts = mapAttrs' (
        _name: instance: nameValuePair instance.domain (virtualHost instance)
      ) consumingInstances;
    })
  ];
}
