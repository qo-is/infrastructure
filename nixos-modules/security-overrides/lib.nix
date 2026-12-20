{ lib, pkgs }:
let
  inherit (lib) versionAtLeast versionOlder warnIf;
  inherit (pkgs.stdenv.hostPlatform) system;
in
{
  # Packages of the nixpkgs commit `rev` (e.g. the backport merge commit).
  # Get `narHash` with: nix flake prefetch github:NixOS/nixpkgs/<rev>
  nixpkgsAt =
    {
      rev,
      narHash,
    }:
    import (fetchTree {
      type = "github";
      owner = "NixOS";
      repo = "nixpkgs";
      inherit rev narHash;
    }) { inherit system; };

  # Use `override` until `stable` contains the fix (version `fixedIn`).
  # Fails if `override` does not contain the fix.
  # Warns when stable contains the fix, then remove the override.
  # Set `fixedIn = null` if the fix is a patch without a version change. Then no check occurs.
  securityOverride =
    {
      stable,
      override,
      fixedIn,
      reason,
    }:
    if fixedIn == null then
      override
    else if versionOlder override.version fixedIn then
      throw "Security override for ${override.pname} (${reason}): override has ${override.version}, fix needs ${fixedIn}."
    else
      warnIf (versionAtLeast stable.version fixedIn)
        "Security override for ${stable.pname} (${reason}) is obsolete: stable has ${stable.version}. Remove it from nixos-modules/security-overrides."
        override;

  warnWhenSecure =
    package: value:
    warnIf ((package.meta.knownVulnerabilities or [ ]) == [ ])
      "Security workaround for ${package.name} is obsolete: it has no known vulnerabilities anymore. Remove it from nixos-modules/security-overrides."
      value;
}
