{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
let
  inherit (lib)
    attrNames
    drop
    getExe
    getExe'
    head
    listToAttrs
    mkDefault
    mkEnableOption
    mkForce
    mkIf
    mkOption
    nameValuePair
    pipe
    ;
  inherit (lib.types)
    attrsOf
    listOf
    str
    submodule
    ;
  inherit (pkgs)
    efibootmgr
    sbctl
    systemd
    writeShellScriptBin
    ;
  inherit (pkgs.stdenv.hostPlatform) system;

  cfg = config.qois.lanzaboote;
  luksDevices = config.boot.initrd.luks.devices;
  luksDeviceNames = attrNames luksDevices;
  hasLuksDevices = luksDeviceNames != [ ];
  inherit (config.boot.lanzaboote.measuredBoot) pcrlockPolicy;

  # objcopy stamps each stub with the build time, so the per-ESP builds differ
  # and the shared pcrlock component matches only one ESP:
  # https://github.com/nix-community/lanzaboote/issues/649
  lzbtWithReproducibleStubs = writeShellScriptBin "lzbt" ''
    SOURCE_DATE_EPOCH=1 exec ${getExe inputs.lanzaboote.packages.${system}.lzbt} "$@"
  '';

  mkAdditionalCryptenrollService =
    name:
    nameValuePair "auto-cryptenroll-${name}" {
      after = [ "auto-cryptenroll.service" ];
      requires = [ "auto-cryptenroll.service" ];
      wantedBy = [ "multi-user.target" ];
      unitConfig = {
        ConditionPathExists = "!/var/lib/auto-cryptenroll-${name}/1";
        ConditionSecurity = "uefi-secureboot";
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        StateDirectory = "auto-cryptenroll-${name}";
      };
      script = ''
        ${getExe' systemd "systemd-cryptenroll"} \
          --wipe-slot=tpm2 --tpm2-device=auto --unlock-tpm2-device=auto \
          --tpm2-pcrlock=${pcrlockPolicy} ${luksDevices.${name}.device}
        touch /var/lib/auto-cryptenroll-${name}/1
      '';
    };
in
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  options.qois.lanzaboote = {
    enable = mkEnableOption ''
      UEFI Secure Boot via Lanzaboote with measured boot, binding all initrd
      LUKS devices to the TPM2 so they unlock without a passphrase
    '';

    extraEfiSysMountPoints = mkOption {
      type = listOf str;
      default = [ ];
      description = ''
        Additional ESP mount points to install signed boot artifacts to, besides
        `boot.loader.efi.efiSysMountPoint`. Used for mirrored multi-disk ESP setups.
      '';
    };
  };

  # Without tpm2-device, systemd-cryptsetup makes a single token attempt and
  # falls back to the passphrase prompt if the TPM driver isn't probed yet;
  # with it, it waits for the TPM device to appear.
  options.boot.initrd.luks.devices = mkOption {
    type = attrsOf (submodule {
      config.crypttabExtraOpts = mkIf cfg.enable [ "tpm2-device=auto" ];
    });
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = hasLuksDevices -> config.boot.initrd.systemd.enable;
        message = "qois.lanzaboote TPM2 LUKS unlock requires boot.initrd.systemd.enable.";
      }
    ];

    # Lanzaboote installs via boot.loader.external and replaces systemd-boot's installer.
    boot.loader.systemd-boot.enable = mkForce false;

    environment.systemPackages = [
      efibootmgr
      sbctl
    ];

    boot.lanzaboote = {
      enable = true;
      package = lzbtWithReproducibleStubs;
      pkiBundle = "/var/lib/sbctl";
      inherit (cfg) extraEfiSysMountPoints;

      autoGenerateKeys.enable = true;
      autoEnrollKeys = {
        enable = true;
        autoReboot = false;
        includeMicrosoftKeys = true;
      };

      configurationLimit = mkDefault 4;

      measuredBoot = {
        enable = true;
        pcrs = [
          0
          1
          2
          3
          4
          7
        ];

        # Upstream supports a single device. It also regenerates the pcrlock
        # policy, which the additional per-device services below reuse.
        autoCryptenroll = mkIf hasLuksDevices {
          enable = true;
          autoReboot = false;
          device = luksDevices.${head luksDeviceNames}.device;
        };
      };
    };

    systemd.services = pipe luksDeviceNames [
      (drop 1)
      (map mkAdditionalCryptenrollService)
      listToAttrs
    ];
  };
}
