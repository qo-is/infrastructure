{
  lib,
  fetchurl,
  kanidmWithSecretProvisioning_1_12,
}:
let
  inherit (lib) filter hasSuffix;
in
# With the patch in nixpkgs, kanidm-provision cannot set client secrets at the first start with
# a new database. Remove this override when nixpkgs has the fix:
# https://github.com/oddlama/kanidm-provision/issues/49
kanidmWithSecretProvisioning_1_12.overrideAttrs (old: {
  patches = [
    (fetchurl {
      url = "https://raw.githubusercontent.com/oddlama/kanidm-provision/0bb668826a42b212b916333edd2e0934b7fce27a/patches/1.12.2-oauth2-basic-secret-modify.patch";
      hash = "sha256-Eiqb7Crhanb30csFCoYQjSbwQ/a7mqkwI0f80rEWS9Y=";
    })
  ]
  ++ filter (patch: !hasSuffix "oauth2-basic-secret-modify.patch" (toString patch)) old.patches;
})
