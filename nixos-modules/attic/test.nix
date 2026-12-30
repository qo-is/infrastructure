{
  inputs,
  ...
}:
let
  certs = import "${inputs.nixpkgs}/nixos/tests/common/acme/server/snakeoil-certs.nix";
  serverDomain = certs.domain;
in
{
  args = { inherit serverDomain; };

  nodes.server =
    { pkgs, lib, ... }:
    let
      inherit (lib) mkForce;
      inherit (pkgs) postgresql writeText;
    in
    {
      security.pki.certificateFiles = [ certs.ca.cert ];
      networking.hosts."127.0.0.1" = [ serverDomain ];
      qois.attic = {
        enable = true;
        domain = serverDomain;
        environmentFile = writeText "attic-test-env" ''
          ATTIC_SERVER_TOKEN_HS256_SECRET_BASE64=dGVzdC1vbmx5LXNlY3JldC10ZXN0LW9ubHktc2VjcmV0LXRlc3Qtb25seS1zZWNyZXQtdGVzdC1vbmx5
        '';
      };

      qois.postgresql.package = postgresql;

      services.nginx.virtualHosts.${serverDomain} = {
        enableACME = mkForce false;
        sslCertificate = certs.${serverDomain}.cert;
        sslCertificateKey = certs.${serverDomain}.key;
      };

      sops.secrets = mkForce { };
    };
}
