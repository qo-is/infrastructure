{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (lib)
    attrsToList
    mapAttrs
    mkEnableOption
    mkIf
    mkOption
    pipe
    types
    ;
  inherit (lib.types) attrsOf listOf str;

  cfg = config.qois.vpn-server;
  cfgLoadbalancer = config.qois.loadbalancer;
  vnet = config.qois.meta.network.virtual;
  defaultDnsRecords =
    (mapAttrs (_name: _value: vnet.backplane.hosts.lindberg.v4.ip) cfgLoadbalancer.domains)
    // {
      "vpn.qo.is" = vnet.backplane.hosts.cyprianspitz.v4.ip;
    };
in
{

  options.qois.vpn-server = {
    enable = mkEnableOption "Enable vpn server services";
    domain = mkOption {
      description = "Domain for the VPN admin server";
      type = types.str;
      default = "vpn.qo.is";
    };
    dnsRecords = mkOption {
      description = "DNS records to add to Hosts";
      type = attrsOf str;
      default = defaultDnsRecords;
    };
    wheelUsers = mkOption {
      description = "Kanidm emails of users that can change configurations";
      type = listOf str;
      default = [ ];
    };
  };

  config = mkIf cfg.enable ({

    environment.systemPackages = [ pkgs.headscale ];

    systemd.services.headscale.after = [ "wireguard-wg-backplane.service" ];

    qois.backup-client.includePaths =
      with config.services.headscale.settings;
      (
        [
          database.sqlite.path
          #derp.server.private_key_path # Currently not used
          noise.private_key_path
        ]
        ++ derp.paths
      );

    networking.firewall.checkReversePath = "loose";
    networking.firewall.allowedTCPPorts =
      let
        inherit (config.services.nginx)
          defaultSSLListenPort
          defaultHTTPListenPort
          ;
      in
      [
        # open nginx ports to allow loadbalancer access from other backplane hosts
        defaultSSLListenPort
        defaultHTTPListenPort
      ];
    networking.firewall.allowedUDPPorts = [
      41641
    ];
    services.headscale =
      let
        vpnNet = vnet.vpn;
        vpnNetPrefix = "${vpnNet.v4.id}/${toString vpnNet.v4.prefixLength}";
        backplaneNetPrefix = "${vnet.backplane.v4.id}/${builtins.toString vnet.backplane.v4.prefixLength}";
      in
      {
        enable = true;
        address = "127.0.0.1";
        port = 46084;
        settings = {
          server_url = "https://${cfg.domain}:443";
          trusted_proxies = [ "${config.services.headscale.address}/32" ];

          log.level = "warn";

          dns = {
            base_domain = vpnNet.domain;
            magic_dns = true;
            nameservers.global = [ "127.0.0.1" ];
            search_domains = [
              # First is base_domain by default with magic_dns
              vnet.backplane.domain
            ];
            extra_records = pipe cfg.dnsRecords [
              attrsToList
              (map (val: val // { type = "A"; }))
            ];
          };

          ip_prefixes = [ vpnNetPrefix ];

          policy =
            let
              # Note: headscale has limited acl support currently. This might change in the future.
              aclPolicy = {
                groups = {
                  "group:wheel" = cfg.wheelUsers;
                };
                tagOwners = {
                  "tag:srv" = [ "srv@" ]; # srv tag ist owned by srv user
                };
                autoApprovers = {
                  exitNode = [
                    "tag:srv"
                    "group:wheel"
                  ];
                  routes = {
                    ${backplaneNetPrefix} = [ "tag:srv" ];
                  };
                };

                acls = [
                  # Allow all communication from and to srv tagged hosts
                  {
                    action = "accept";
                    src = [
                      "tag:srv"
                      "srv@"
                    ];
                    dst = [ "*:*" ];
                  }
                  {
                    action = "accept";
                    src = [ "*" ];
                    dst = [
                      "tag:srv:*"
                      "srv@:*"
                    ];
                  }

                  # Allow access to all connected hosts for wheels
                  {
                    action = "accept";
                    src = [ "group:wheel" ];
                    dst = [ "*:*" ];
                  }
                ];
              };
            in
            {
              mode = "file";
              path = pkgs.writeTextFile {
                name = "acls";
                text = builtins.toJSON aclPolicy;
              };
            };
        };
      };

    networking.hosts."127.0.0.1" = [ cfg.domain ];
    services.nginx = {
      enable = true;
      defaultSSLListenPort = 8443;
      defaultHTTPListenPort = 8080;

      virtualHosts.${cfg.domain} = {
        forceSSL = true;
        enableACME = true;
        locations."= /".return = "302 https://docs-ops.qo.is/nixos-modules/vpn-server/index.html";
        locations."/" = {
          proxyPass = "http://127.0.0.1:${toString config.services.headscale.port}";
          proxyWebsockets = true;
          extraConfig = ''
            proxy_buffering off;
            proxy_set_header True-Client-IP "";
          '';
        };
      };
    };
  });
}
