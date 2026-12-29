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
  nixosModuleTests = import ./nixos-modules {
    inherit (pkgs) lib testers;
    defaultModule = self.nixosModules.default;
    inherit inputSubsetForNixosConfigurations;
    inherit (self.lib) getSubDirs isFolderWithFile;
  };
  nixosConfigurationBuilds = import ./nixos-configurations inputs;
  deployChecks = deployPkgs.deploy-rs.lib.deployChecks self.deploy;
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
