{
  self,
  inputSubsetForNixosConfigurations,
  system,
  pkgs,
  deployPkgs,
  treefmt-nix,
  flakeSelfSpecialUsage,
  ...
}@inputs:
let
  inherit (pkgs.lib) concatMapAttrs mapAttrs' nameValuePair;
  nixosModuleTests = import ./nixos-modules {
    inherit (pkgs) lib testers;
    defaultModule = self.nixosModules.default;
    inherit inputSubsetForNixosConfigurations;
    inherit (self.lib) getSubDirs isFolderWithFile;
  };
  nixosConfigurationBuilds = import ./nixos-configurations inputs;
  deployChecks = concatMapAttrs (
    nodeName: node:
    mapAttrs' (checkName: check: nameValuePair "${checkName}-${nodeName}" check) (
      deployPkgs.deploy-rs.lib.deployChecks (self.deploy // { nodes.${nodeName} = node; })
    )
  ) self.deploy.nodes;
in
{
  ${system} = {
    formatting = (treefmt-nix.lib.evalModule pkgs ../treefmt.nix).config.build.check flakeSelfSpecialUsage;

    packages = import ./packages inputs;

    topology = self.topology.${system}.config.output;
  }
  // nixosModuleTests
  // nixosConfigurationBuilds
  // deployChecks;
}
