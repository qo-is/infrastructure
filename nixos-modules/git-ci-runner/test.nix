{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (builtins) toJSON;
  inherit (lib) genAttrs mkForce stringAfter;
  inherit (pkgs)
    age
    runCommand
    sops
    writeText
    ;

  certs = import "${inputs.nixpkgs}/nixos/tests/common/acme/server/snakeoil-certs.nix";
  serverDomain = certs.domain;
  ageKeyFile = "/var/lib/sops-nix/key.txt";
  sharedSecrets = [
    "msmtp/password"
    "wgautomesh/gossip-secret"
  ];

  sopsSecrets =
    runCommand "git-ci-runner-test-secrets"
      {
        nativeBuildInputs = [
          age
          sops
        ];
      }
      ''
        mkdir $out
        age-keygen -o $out/age-key.txt
        sops encrypt --age "$(age-keygen -y $out/age-key.txt)" \
          --input-type json --output-type yaml \
          ${
            writeText "secrets.json" (toJSON {
              msmtp.password = "unused";
              wgautomesh.gossip-secret = "unused";
              forgejo.runner-secret = {
                default = "0123456789abcdef0123456789abcdef01234567";
                nix0 = "fedcba9876543210fedcba9876543210fedcba98";
              };
            })
          } > $out/secrets.yaml
      '';
in
{
  args = {
    defaultUuid = "30313233-3435-3637-3839-616263646566";
    nix0Uuid = "66656463-6261-3938-3736-353433323130";
  };

  nodes.server =
    { config, ... }:
    {
      virtualisation = {
        memorySize = 3072;
        diskSize = 4096;
        containers.storage.settings.storage.driver = mkForce "vfs";
      };
      security.pki.certificateFiles = [ certs.ca.cert ];

      qois.postgresql.package = pkgs.postgresql;
      qois.git = {
        enable = true;
        domain = serverDomain;
        msmtpPasswordFile = writeText "msmtp-test-password" "dummy";
        runnerSecretsFileFor = mkForce (_host: config.sops.defaultSopsFile);
        actionsRunners.server = [
          "default"
          "nix0"
        ];
      };
      qois.git-ci-runner = {
        enable = true;
        domain = serverDomain;
        nixInstances = 1;
      };

      services.nginx.virtualHosts.${serverDomain} = {
        enableACME = mkForce false;
        sslCertificate = certs.${serverDomain}.cert;
        sslCertificateKey = certs.${serverDomain}.key;
      };

      sops = {
        defaultSopsFile = "${sopsSecrets}/secrets.yaml";
        validateSopsFiles = false;
        age = {
          keyFile = ageKeyFile;
          sshKeyPaths = mkForce [ ];
        };
        gnupg.sshKeyPaths = mkForce [ ];
        secrets = genAttrs sharedSecrets (_name: {
          sopsFile = mkForce config.sops.defaultSopsFile;
        });
      };
      system.activationScripts = {
        sops-test-age-key = stringAfter [ ] ''
          install -D -m 0400 ${sopsSecrets}/age-key.txt ${ageKeyFile}
        '';
        setupSecrets.deps = [ "sops-test-age-key" ];
      };
    };
}
