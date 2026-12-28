{
  config,
  lib,
  ...
}:
let
  inherit (lib)
    concatMapStrings
    concatLists
    listToAttrs
    mapAttrsToList
    mkIf
    mkOption
    nameValuePair
    ;
  inherit (lib.types)
    attrsOf
    functionTo
    listOf
    path
    str
    ;

  cfg = config.qois.git;
  forgejo = config.services.forgejo;
  registrationUnit = "forgejo-register-runners";

  runners = concatLists (
    mapAttrsToList (
      host: instances:
      map (instance: {
        name = "${host}-${instance}";
        inherit host instance;
      }) instances
    ) cfg.actionsRunners
  );

  secretName = runner: "forgejo/runner-secret/${runner.host}/${runner.instance}";
in
{
  options.qois.git = {
    actionsRunners = mkOption {
      type = attrsOf (listOf str);
      default = { };
      example = {
        lindberg-build = [
          "default"
          "nix0"
        ];
      };
      description = ''
        Runner instances per runner host to register with Forgejo as `<host>-<instance>`.
        Each runner connects with the secret `forgejo/runner-secret/<instance>` from the sops
        file `runnerSecretsFileFor` gives for its host; Forgejo derives the runner's UUID from it.

        Create the secret for a new instance, then deploy this host before the runner host:

        ```bash
        sops set private/nixos-modules/git-ci-runner/<host>.sops.yaml \
          '["forgejo"]["runner-secret"]["<instance>"]' "\"$(openssl rand -hex 20)\""
        ```

        A new runner host needs the file first:

        ```bash
        file=private/nixos-modules/git-ci-runner/<host>.sops.yaml
        echo '{}' | sops encrypt --filename-override "$file" --input-type yaml --output-type yaml /dev/stdin > "$file"
        ```
      '';
    };

    runnerSecretsFileFor = mkOption {
      type = functionTo path;
      description = ''
        Maps a runner host name to the sops file holding its runner secrets. The file is
        encrypted for that host and for the host running Forgejo.
      '';
    };
  };

  config = mkIf (cfg.enable && runners != [ ]) {
    sops.secrets = listToAttrs (
      map (
        runner:
        nameValuePair (secretName runner) {
          sopsFile = cfg.runnerSecretsFileFor runner.host;
          key = "forgejo/runner-secret/${runner.instance}";
          restartUnits = [ "${registrationUnit}.service" ];
        }
      ) runners
    );

    systemd.services.${registrationUnit} = {
      description = "Register Forgejo Actions runners";
      wantedBy = [ "multi-user.target" ];
      requires = [ "forgejo.service" ];
      after = [ "forgejo.service" ];
      environment = {
        USER = forgejo.user;
        HOME = forgejo.stateDir;
        FORGEJO_WORK_DIR = forgejo.stateDir;
        FORGEJO_CUSTOM = forgejo.customDir;
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = forgejo.user;
        Group = forgejo.group;
        LoadCredential = map (
          runner: "${runner.name}:${config.sops.secrets.${secretName runner}.path}"
        ) runners;
      };
      script = concatMapStrings (runner: ''
        ${forgejo.package}/bin/forgejo forgejo-cli actions register --keep-labels \
          --name ${runner.name} --secret-file "$CREDENTIALS_DIRECTORY/${runner.name}"
      '') runners;
    };
  };
}
