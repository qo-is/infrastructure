{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    boolToString
    mapAttrs
    mkAfter
    mkIf
    mkOption
    ;
  inherit (lib.types) attrsOf bool submodule;
  inherit (pkgs) curl jq writeShellApplication;

  cfg = config.qois.kanidm;
  provision = config.services.kanidm.provision;

  settings = (pkgs.formats.json { }).generate "kanidm-oauth2-consent.json" {
    url = provision.instanceUrl;
    inherit (provision) acceptInvalidCerts;
    clients = mapAttrs (_client: clientCfg: boolToString clientCfg.consentPrompt) cfg.oauth2Clients;
  };

  setOauth2Consent = writeShellApplication {
    name = "kanidm-set-oauth2-consent";
    runtimeInputs = [
      curl
      jq
    ];
    text = builtins.readFile ./kanidm-api.sh + builtins.readFile ./oauth2-consent.sh;
  };
in
{
  options.qois.kanidm.oauth2Clients = mkOption {
    type = attrsOf (submodule {
      options.consentPrompt = mkOption {
        type = bool;
        default = false;
        description = ''
          Whether kanidm asks a person for consent at the first login to the application.
          Kanidm does not let you disable the prompt for public clients.
        '';
      };
    });
  };

  # kanidm-provision has no option for the consent prompt. Remove this module when it does:
  # https://github.com/oddlama/kanidm-provision/pull/37
  config = mkIf cfg.enable {
    systemd.services.kanidm.serviceConfig.ExecStartPost = mkAfter [
      "${setOauth2Consent}/bin/kanidm-set-oauth2-consent ${settings} ${cfg.idmAdminPasswordFile}"
    ];
  };
}
