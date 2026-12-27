{ lib, ... }:
let
  inherit (lib)
    attrNames
    attrValues
    concatStringsSep
    filter
    hasPrefix
    mkForce
    ;

  lanzabooteNode = {
    # lzbt reads the generation number from the system profile, which a test VM lacks.
    systemd.tmpfiles.rules = [
      "L+ /nix/var/nix/profiles/system-1-link - - - - /run/current-system"
    ];

    virtualisation.useEFIBoot = true;
    virtualisation.tpm.enable = true;
    system.switch.enable = true;

    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.timeout = mkForce 0;

    # Mount point stand-in for a second ESP, as in upstream's extra-efi-partitions test.
    fileSystems."/boot2" = {
      device = "none";
      fsType = "tmpfs";
    };

    qois.lanzaboote = {
      enable = true;
      extraEfiSysMountPoints = [ "/boot2" ];
    };
  };
in
{ config, ... }:
let
  luksConfig = config.nodes.luksEvalOnly;
in
{
  nodes.machine = lanzabooteNode;

  # Never started: initrd would wait for the LUKS devices forever. Only its
  # evaluated config is inspected through `args`.
  nodes.luksEvalOnly = {
    imports = [ lanzabooteNode ];
    # The default VM filesystems force boot.initrd.luks.devices to be empty.
    virtualisation.useDefaultFilesystems = false;
    virtualisation.fileSystems."/" = {
      device = "/dev/vda";
      fsType = "ext4";
    };
    boot.initrd.systemd.enable = true;
    boot.initrd.luks.devices = {
      alpha.device = "/dev/vdb";
      beta.device = "/dev/vdc";
    };
  };

  args = {
    luksCrypttabOpts = concatStringsSep ";" (
      map (device: concatStringsSep "," device.crypttabExtraOpts) (
        attrValues luksConfig.boot.initrd.luks.devices
      )
    );
    primaryCryptenrollDevice = luksConfig.boot.lanzaboote.measuredBoot.autoCryptenroll.device;
    cryptenrollServices = concatStringsSep "," (
      filter (hasPrefix "auto-cryptenroll") (attrNames luksConfig.systemd.services)
    );
  };
}
