# Pi Roam's own release, as https://pi.dev/roam/install.sh unpacks it. To update:
#   curl -fsSL https://dl.earendil.com/pi-roam/stable/manifest.json -o pkgs/pi-roam/manifest.json
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  patchelf,
  runtimeShell,
}:

let
  manifest = lib.importJSON ./manifest.json;
  fetchPiece =
    { file, sha256, ... }:
    fetchurl {
      url = "https://dl.earendil.com/pi-roam/stable/files/${file}";
      inherit sha256;
    };

  systems = {
    aarch64-darwin = "darwin-arm64";
    aarch64-linux = "linux-arm64";
    x86_64-linux = "linux-x64";
  };
  node = fetchPiece manifest.pieces.node.${systems.${stdenv.hostPlatform.system}};
  # Every system's daemon: Roam copies them to the machines it reaches over SSH.
  daemons = map fetchPiece (lib.attrValues manifest.pieces.piEnv);
in
assert manifest.format == 2;
stdenvNoCC.mkDerivation {
  pname = "pi-roam";
  version = manifest.build;

  dontUnpack = true;
  # fixup would also rewrite the daemons meant for other machines
  dontFixup = true;

  nativeBuildInputs = lib.optional stdenv.hostPlatform.isLinux patchelf;

  installPhase = ''
    runHook preInstall

    root=$out/lib/pi-roam
    mkdir -p $out/bin $root/node $root/pi-env
    tar -xzf ${fetchPiece manifest.pieces.pi-roam} -C $root
    tar -xzf ${node} -C $root/node
    for daemon in ${toString daemons}; do
      tar -xzf $daemon -C $root/pi-env
    done

    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
        --set-rpath '$ORIGIN/../lib:${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}' \
        $root/node/bin/node
    ''}

    cat > $out/bin/pi-roam <<EOF
    #!${runtimeShell}
    exec $root/node/bin/node $root/node_modules/@earendil-works/pi-roam/dist/pi-roam.js "\$@"
    EOF
    chmod +x $out/bin/pi-roam

    runHook postInstall
  '';

  meta = {
    description = "Browser workspace for Pi agents";
    homepage = "https://pi.dev/roam";
    mainProgram = "pi-roam";
    platforms = lib.attrNames systems;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
