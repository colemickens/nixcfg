{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  wayland-scanner,
  makeWrapper,
  ctestCheckHook,
  python3,
  dbus,
  wayland,
  wayland-protocols,
  libdrm,
  openssl,
  pipewire,
  systemd,
  libei,
  cairo,
  curl,
  glib,
  libgbm,
  libva,
  libxkbcommon,
  pam,
  pango,
  x264,
  libnotify,
  wl-clipboard,
  xdg-utils,
}:

let
  # Loaded with dlopen().
  runtimeLibs = lib.makeLibraryPath [
    cairo
    curl
    glib
    libgbm
    libva
    libxkbcommon
    pam
    pango
    wayland
    x264
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tailremote";
  version = "2.5.1";

  src = fetchFromGitHub {
    owner = "LewisOrton";
    repo = "tailremote";
    tag = "v${finalAttrs.version}";
    hash = "sha256-r12cGO6ju5S2a7cC3HIcKVmNIO1zWyftm019LPb5v6U=";
  };

  # Finds NixOS' tailscale. Without it TailRemote decides that Tailscale is not
  # installed, and listens on the LAN over plain HTTP instead.
  # Also stops it serving ~/web as its web UI.
  patches = [ ./tailremote-nixos.patch ];

  postPatch = ''
    substituteInPlace linux/src/main.c \
      --replace-fail /usr/share/tailremote "$out/share/tailremote"
    substituteInPlace linux/packaging/tailremote-host.service linux/packaging/tailremote.desktop \
      --replace-fail /usr/bin/tailremote "$out/bin/tailremote"

    # It wants a directory that root or the user owns. In the sandbox /tmp is
    # neither, so use one that the test creates.
    substituteInPlace linux/tests/test_wol.c --replace-fail '"/tmp/' '"/tmp/tailremote-test/'
  '';

  cmakeDir = "../linux";
  cmakeFlags = [
    (lib.cmakeFeature "TAILREMOTE_VERSION" finalAttrs.version)
    # The plain ones can't index the static libraries, which are built with LTO.
    (lib.cmakeFeature "CMAKE_AR" "${stdenv.cc.cc}/bin/gcc-ar")
    (lib.cmakeFeature "CMAKE_RANLIB" "${stdenv.cc.cc}/bin/gcc-ranlib")
  ];

  strictDeps = true;
  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    wayland-scanner
    makeWrapper
  ];
  buildInputs = [
    wayland
    wayland-protocols
    libdrm
    openssl
    pipewire
    systemd
    libei
    pam
  ];

  doCheck = true;
  dontUseNinjaCheck = true; # it would run instead of ctestCheckHook
  nativeCheckInputs = [
    ctestCheckHook
    python3
    dbus
  ];
  preCheck = ''
    export LD_LIBRARY_PATH=${runtimeLibs}
    export HOME=$(mktemp -d)
  '';

  # These need things that the build sandbox lacks: /usr/bin, multicast, or
  # reliable timing.
  disabledTests = [
    "test_cli_subcommands"
    "test_deb_packaging_contract"
    "test_mdns"
    "test_proc"
    "test_tailhttp_contract"
    "test_update_check"
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 tailremote -t $out/bin
    install -Dm644 ../linux/packaging/tailremote-host.service -t $out/lib/systemd/user
    install -Dm644 ../linux/packaging/tailremote.desktop -t $out/share/applications
    install -Dm644 ../web/icon.svg $out/share/icons/hicolor/scalable/apps/tailremote.svg
    mkdir -p $out/share/tailremote
    cp -r ../web $out/share/tailremote/web
    runHook postInstall
  '';

  # An unusable update URL turns off the update check, which would offer a .deb.
  postFixup = ''
    patchelf --add-rpath ${runtimeLibs} $out/bin/tailremote
    wrapProgram $out/bin/tailremote \
      --set TAILREMOTE_UPDATE_URL none \
      --suffix PATH : ${
        lib.makeBinPath [
          curl
          libnotify
          systemd
          wl-clipboard
          xdg-utils
        ]
      }
  '';

  meta = {
    description = "Remote desktop host for Wayland, viewed in a browser over Tailscale";
    homepage = "https://tailremote.com/";
    license = lib.licenses.agpl3Only;
    platforms = lib.platforms.linux;
    mainProgram = "tailremote";
  };
})
