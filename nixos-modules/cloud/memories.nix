{
  stdenv,
  buildGoModule,
  exiftool,
  fetchurl,
  ffmpeg-headless,
  fetchFromGitHub,
  lib,
  replaceVars,
}:
let
  inherit (lib) getExe getExe' licenses;
  version = "11.1.5";

  meta = {
    homepage = "https://apps.nextcloud.com/apps/memories";
    changelog = "https://github.com/pulsejet/memories/blob/v${version}/CHANGELOG.md";
    license = licenses.agpl3Only;
  };

  go-vod = buildGoModule {
    pname = "go-vod";
    inherit version meta;

    src = fetchFromGitHub {
      owner = "pulsejet";
      repo = "memories";
      tag = "v${version}";
      hash = "sha256-A9xreE2po5sSl1FJmyYAuORDeAEMlaLJdsCo3G927sw=";
    };

    sourceRoot = "source/go-vod";
    vendorHash = "sha256-8dIV0Xdr8q4KTLmfX0/q29Py6hVpTFvPP1+JdwENvE4=";
  };
in
stdenv.mkDerivation {
  pname = "nextcloud-app-memories";
  inherit version meta;

  src = fetchurl {
    url = "https://github.com/pulsejet/memories/releases/download/v${version}/memories.tar.gz";
    hash = "sha256-YBcFX53LXmUlu0rS8zmN6Ri5LKDShWNbT08RcCgFBQg=";
  };

  patches = [
    (replaceVars ./memories-paths.diff {
      exiftool = getExe exiftool;
      ffmpeg = getExe ffmpeg-headless;
      ffprobe = getExe' ffmpeg-headless "ffprobe";
      go-vod = getExe' go-vod "go-vod";
    })
  ];

  postPatch = ''
    rm appinfo/signature.json
    rm -r bin-ext/
    sed -i "s/EXIFTOOL_VER = .*/EXIFTOOL_VER = '${exiftool.version}';/" lib/Service/BinExt.php
  '';

  installPhase = ''
    cp -r . $out
  '';
}
