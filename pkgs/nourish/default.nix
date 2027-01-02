{
  lib,
  rustPlatform,
  nodejs,
  pkg-config,
  protobuf,
  makeBinaryWrapper,
  dbus,
  ffmpeg,
  hwdata,
  libdisplay-info,
  libdrm,
  libgbm,
  libglvnd,
  libinput,
  libpulseaudio,
  libva,
  libxkbcommon,
  pam,
  pixman,
  seatd,
  systemd,
  vulkan-loader,
  wayland,
  xkeyboard_config,
  xwayland,

  src, # the `nourish` flake input
}:

let
  workspace = "compositor.kernel/kernel.loader";
in
rustPlatform.buildRustPackage {
  pname = "nourish";
  version = "${lib.trim (builtins.readFile "${src}/VERSION")}-${src.shortRev or "dirty"}";
  inherit src;
  patches = [
    ./linear-scanout.patch
    ./display-scale.patch
    # Picking `mp-grayscale` crashes it in manzanix's VM without this.
    ./only-share-images-when-supported.patch
  ];

  cargoLock.lockFile = "${src}/${workspace}/Cargo.lock";
  cargoRoot = workspace;
  buildAndTestSubdir = workspace;

  # The Cargo.toml files are not in git: upstream generates them before each build.
  postPatch = ''
    node compositor.workspace/workspace.generate.js

    substituteInPlace compositor.extension/compositor.configurator/configurator.hardware/hardware.gpu/gpu.base/base.rs \
      --replace-fail /usr/share/hwdata/pci.ids ${hwdata}/share/hwdata/pci.ids
    substituteInPlace compositor.extension/compositor.configurator/configurator.settings/settings.surface/surface.catalog/catalog.rs \
      --replace-fail /usr/share/X11/xkb ${xkeyboard_config}/share/X11/xkb
  '';

  # Upstream's everyday `release-fast` profile, which nixpkgs' cargo hook rejects for
  # its dash. Upstream's `release` has fat LTO, which takes far longer to link.
  env = {
    CARGO_PROFILE_RELEASE_LTO = "false";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
    CARGO_PROFILE_RELEASE_DEBUG = "0";
  };
  # Run on a TTY, not in a window.
  buildNoDefaultFeatures = true;
  buildFeatures = [ "backend-native" ];
  doCheck = false;

  nativeBuildInputs = [
    nodejs
    pkg-config
    protobuf
    makeBinaryWrapper
    rustPlatform.bindgenHook
  ];

  buildInputs = [
    dbus
    ffmpeg
    libdisplay-info
    libdrm
    libgbm
    libglvnd
    libinput
    libpulseaudio
    libva
    libxkbcommon
    pam
    pixman
    seatd
    systemd
    wayland
  ];

  # These are opened at run time. An rpath, unlike LD_LIBRARY_PATH, does not leak
  # into the apps that the compositor starts.
  postFixup = ''
    patchelf --add-rpath ${
      lib.makeLibraryPath [
        libglvnd
        libva
        libxkbcommon
        vulkan-loader
        wayland
      ]
    } $out/bin/y5_compositor
    wrapProgram $out/bin/y5_compositor \
      --suffix PATH : ${
        lib.makeBinPath [
          dbus
          ffmpeg
          systemd
          xwayland
        ]
      }
  '';

  meta = {
    description = "Wayland compositor with an infinite, zoomable canvas";
    homepage = "https://github.com/y5-snowies/nourish";
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = lib.platforms.linux;
    mainProgram = "y5_compositor";
  };
}
