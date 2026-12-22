{
  inputs,
  ...
}:
{
  qois.kanidm.secretsFileFor = host: "${inputs.private}/nixos-modules/kanidm/${host}.sops.yaml";
}
