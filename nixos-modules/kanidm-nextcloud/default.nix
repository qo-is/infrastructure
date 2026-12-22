{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    attrValues
    concatStringsSep
    escapeShellArg
    flatten
    genAttrs
    getExe
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    pipe
    unique
    ;
  inherit (lib.types) listOf str;
  inherit (pkgs) nextcloud35 writeShellApplication;

  cfg = config.qois.kanidm-nextcloud;
  party = config.qois.kanidm-relying-party.nextcloud;
  kanidm = config.qois.kanidm;
  cloud = config.qois.cloud;
  nextcloud = config.services.nextcloud;

  adminGroup = "sysadmin";
  usersGroup = "nextcloud-users";
  providerUnit = "nextcloud-kanidm-provider";

  roles = {
    ${adminGroup} = [ "admin" ];
    ${usersGroup} = [ usersGroup ];
  }
  // genAttrs cfg.groups (group: [ group ]);

  syncedGroupsRegex = pipe roles [
    attrValues
    flatten
    unique
    (concatStringsSep "|")
    (groups: "^(${groups})$")
  ];

  discoveryUrl = "https://${kanidm.domain}/oauth2/openid/${party.clientId}/.well-known/openid-configuration";

  # Creates the provider, or updates it if it exists.
  upsertProvider = writeShellApplication {
    name = "nextcloud-upsert-kanidm-provider";
    runtimeInputs = [ nextcloud.occ ];
    text = ''
      nextcloud-occ user_oidc:provider ${escapeShellArg kanidm.domain} \
        --clientid ${escapeShellArg party.clientId} \
        --clientsecret-file ${party.secretFiles.consumer} \
        --discoveryuri ${escapeShellArg discoveryUrl} \
        --scope ${escapeShellArg (concatStringsSep " " party.scopes)} \
        --unique-uid 0 \
        --mapping-uid preferred_username \
        --mapping-display-name name \
        --mapping-email email \
        --group-provisioning 1 \
        --mapping-groups groups \
        --group-whitelist-regex ${escapeShellArg syncedGroupsRegex}
    '';
  };
in
{
  options.qois.kanidm-nextcloud = {
    enable = mkEnableOption "nextcloud single sign-on through kanidm";

    consumerHost = mkOption {
      type = str;
      default = config.networking.hostName;
      defaultText = "config.networking.hostName";
      description = "Name of the host running nextcloud. Set it on the host running kanidm.";
    };

    groups = mkOption {
      type = listOf str;
      default = [ ];
      description = ''
        Further kanidm groups that become nextcloud groups of the same name. Their members
        may log in, too.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      qois.kanidm-relying-party.nextcloud = {
        enable = true;
        inherit (cfg) consumerHost;
        displayName = "Nextcloud";
        imageFile = "${nextcloud35}/core/img/favicon.svg";
        originUrl = "https://${cloud.domain}/apps/user_oidc/code";
        originLanding = "https://${cloud.domain}/";
        inherit roles;
        consumer = {
          inherit (cloud) enable;
          unit = providerUnit;
          user = "nextcloud";
          group = "nextcloud";
        };
      };
    }

    (mkIf kanidm.enable {
      # Nested, so every sysadmin may log in.
      qois.kanidm.groups.${usersGroup} = [ adminGroup ];
    })

    (mkIf cloud.enable {
      services.nextcloud = {
        extraApps = {
          inherit (nextcloud.package.passthru.packages.apps) user_oidc;
        };
        # kanidm is reached through the backplane, at a private address.
        settings.allow_local_remote_servers = true;
        settings.user_oidc = {
          auto_provision = true;
          # Links a login to the existing account with the same user id.
          soft_auto_provision = true;
        };
      };

      systemd.services.${providerUnit} = {
        description = "Register kanidm as nextcloud login provider";
        wantedBy = [ "multi-user.target" ];
        requires = [ "nextcloud-setup.service" ];
        after = [ "nextcloud-setup.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "nextcloud";
          Group = "nextcloud";
          ExecStart = getExe upsertProvider;
        };
      };
    })
  ]);
}
