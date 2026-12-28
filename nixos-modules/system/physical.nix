{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkForce;

  cfg = config.qois.system.physical;
in
{
  options.qois.system.physical.enable = mkEnableOption "Enable qois physical system configuration";

  config = lib.mkIf cfg.enable {
    environment.systemPackages =
      with pkgs;
      [
        pciutils
        dmidecode
        smartmontools
        iw
        efibootmgr
        efitools
        efivar
        pwgen
        powertop
        lm_sensors
      ]
      ++ [
        # Filesystem & Disk Utilities
        hdparm
        smartmontools
      ]
      ++ [
        # Networking Utilities
        tcpdump
      ];

    srvos.server.docs.enable = true;

    # System Services
    services.fwupd.enable = true;
    systemd.services.fwupd-refresh.serviceConfig.StandardError = mkForce "null";

    services.smartd = {
      enable = true;
      notifications.mail = {
        enable = true;
        sender = "system@qo.is";
        recipient = "sysadmin@qo.is";
      };
    };
  };
}
