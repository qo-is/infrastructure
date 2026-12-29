{ self, pkgs, ... }:
let
  inherit (pkgs.lib) mapAttrs' nameValuePair;
in
mapAttrs' (
  host: nixosConfiguration:
  nameValuePair "nixos-configuration-${host}" nixosConfiguration.config.system.build.toplevel
) self.nixosConfigurations
