{
  inputs,
  ...
}:
{
  qois.git.runnerSecretsFileFor =
    host: "${inputs.private}/nixos-modules/git-ci-runner/${host}.sops.yaml";
}
