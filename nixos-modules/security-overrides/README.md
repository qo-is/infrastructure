# Security Overrides

Use this module to deploy a security fix before it is in the stable channel (`nixpkgs` input).
The overrides apply to all hosts.

Each override takes the package from one pinned nixpkgs commit.
This commit is not a flake input, thus Renovate does not change it.

## Select the fix

Find the backport pull request of the fix to `release-26.11`.
The [PR tracker](https://nixpk.gs/pr-tracker.html) shows which branches and channels have it.
Then use the first case that applies:

1. The fix is in `nixos-26.11-small`: do not add an override. Update the input with `nix flake update nixpkgs`.
1. The backport is merged, but not in the channel: add an override with the merge commit of the backport.
1. The backport is not merged: apply the patch of the pull request with `overrideAttrs` on the stable package.

Do not use a commit of `nixos-unstable`. The versions and dependencies are different from stable.

Get the hash of the commit:

```bash
nix flake prefetch github:NixOS/nixpkgs/<rev>
```

## Add an override

In `default.nix`, set the package option of the service with `securityOverride`.
Use the option of the service (for example `services.nginx.package`), not an overlay.
An overlay causes a rebuild of all packages that use the package.
The helpers `securityOverride` and `nixpkgsAt` are in `lib.nix`:

```nix
inherit (import ./lib.nix { inherit lib pkgs; }) nixpkgsAt securityOverride;
```

```nix
services.nginx.package = securityOverride {
  stable = pkgs.nginxStable;
  override = (nixpkgsAt { rev = "<rev>"; narHash = "sha256-..."; }).nginxStable;
  fixedIn = "1.30.7";
  reason = "CVE-2026-XXXXX";
};
```

## Verify an override

```bash
# Evaluate. Expect the fixed version, no warning and no error.
nix eval --raw .#nixosConfigurations.lindberg.config.services.nginx.package.version

# Build the package only
nix build .#nixosConfigurations.lindberg.config.services.nginx.package --print-out-paths

# Run a VM test that uses the package
nix build .#checks.x86_64-linux.nixos-module-grafana -L
```

Errors:

- `hash mismatch`: the `narHash` is wrong. The error shows the correct hash.
- `override has <version>, fix needs <fixedIn>`: the commit does not contain the fix.

After the deployment, examine the version on the host, for example `ssh root@<host> nginx -v`.

## Deploy

Build, push and deploy.
If it is urgent, deploy only the affected hosts (see [Deployment](../../deploy/README.md)).

## Remove an override

The evaluation shows a warning when the stable package version is `fixedIn` or higher.
Then remove the override.

If the fix is a patch without a version change, set `fixedIn = null`.
Then no check occurs. Remove the override manually when stable has the patch.

## Remove an insecure dependency

If nixpkgs marks a package as insecure that we do not use, remove it from the option that adds it.
Use `warnWhenSecure` from `lib.nix`: it warns when the package has no `knownVulnerabilities` anymore.
Then remove the workaround.

Current workarounds: none.
