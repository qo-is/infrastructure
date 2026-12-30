{ lib, pkgs, ... }:
let
  inherit (lib) mkForce mkIf;
  inherit (pkgs) postgresql_19;
  oldPackage = postgresql_19;
  newPackage = postgresql_19;
in
{
  args = {
    old_version = oldPackage.psqlSchema;
    new_version = newPackage.psqlSchema;
  };

  nodes.server =
    { config, ... }:
    {
      qois.telegraf.enable = mkForce true;
      services.telegraf.extraConfig.agent.interval = mkForce "50ms";
      # Drop the host-level inputs of the telegraf module and srvos; only the inputs the
      # modules under test contribute are relevant here.
      services.telegraf.extraConfig.inputs = mkForce config.qois.telegraf.serviceInputs;

      sops.secrets = mkForce { };

      services.postgresql.enable = true;
      services.postgresql.initdbArgs = [ "--data-checksums" ];
      qois.postgresql.package = oldPackage;

      specialisation = mkIf (oldPackage.psqlSchema != newPackage.psqlSchema) {
        upgraded.configuration = {
          qois.postgresql.package = mkForce newPackage;
          qois.postgresql.upgradeFrom = mkForce oldPackage;
        };
      };
    };
}
