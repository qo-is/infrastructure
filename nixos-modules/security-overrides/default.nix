{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkForce mkIf;
  inherit (pkgs) cloud-hypervisor;
  inherit (import ./lib.nix { inherit lib pkgs; }) warnWhenSecure;
in
{
  config = mkIf config.virtualisation.libvirtd.enable {
    systemd.services.virtchd.path = warnWhenSecure cloud-hypervisor (mkForce [ ]);
  };
}
