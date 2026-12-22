# UTM's QEMU stack for macos-run-as-vm.sh --metal: QEMU's own Cocoa window
# shows the guest's Metal textures directly, which upstream QEMU cannot do.
#
# Everything is pinned to what UTM 5.0.9 ships. virglrenderer is built with
# venus (guest Vulkan) too, but QEMU only uses it when the device asks for it.
{ pkgs }:
let
  inherit (pkgs) lib fetchFromGitHub fetchurl;
  inherit (import ./vm-gl.nix { inherit pkgs; }) angle angle-pc;

  # UTM's libepoxy knows ANGLE's extensions. Without their constants, QEMU
  # and virglrenderer silently compile without the Metal texture path.
  libepoxy = pkgs.libepoxy.overrideAttrs (old: {
    version = "1.5.9-utm";
    src = fetchFromGitHub {
      owner = "utmapp";
      repo = "libepoxy";
      rev = "bf98587477fe68d07b93319ece7b40a7d0e2eabe";
      hash = "sha256-S+tcnL0UojdU4U3qqMQOiOwO8/6Ic2ghI3YUcUUK7DM=";
    };
    # UTM loads ANGLE from its app bundle's frameworks.
    postPatch = old.postPatch + ''
      substituteInPlace src/dispatch_common.c \
        --replace-fail '"EGL.framework/Versions/Current/EGL"' '"${angle}/lib/libEGL.dylib"' \
        --replace-fail '"GLESv1_CM.framework/Versions/Current/GLESv1_CM"' '"${angle}/lib/libGLESv1_CM.dylib"' \
        --replace-fail '"GLESv2.framework/Versions/Current/GLESv2"' '"${angle}/lib/libGLESv2.dylib"'
    '';
    mesonFlags = [
      "-Degl=yes"
      "-Dglx=no"
      "-Dx11=false"
      "-Dtests=false"
    ];
    propagatedBuildInputs = (old.propagatedBuildInputs or [ ]) ++ [ angle-pc ];
    # This fork does not use egl.pc's include path for its own build.
    env = (old.env or { }) // {
      NIX_CFLAGS_COMPILE = toString [
        (old.env.NIX_CFLAGS_COMPILE or "")
        "-I${angle}/include"
      ];
    };
    # epoxy/egl.h includes ANGLE's EGL/eglplatform.h, so every user needs it.
    postFixup = (old.postFixup or "") + ''
      substituteInPlace "$dev/lib/pkgconfig/epoxy.pc" \
        --replace-fail 'Cflags: -I''${includedir}' 'Cflags: -I''${includedir} -I${angle}/include'
    '';
    doCheck = false;
  });

  virglrenderer =
    (pkgs.virglrenderer.override {
      inherit libepoxy;
      vulkanSupport = true;
    }).overrideAttrs
      (old: {
        version = "1.3.0-utm";
        src = fetchFromGitHub {
          owner = "utmapp";
          repo = "virglrenderer";
          rev = "dd0652b13e589c4c124ea79123a3adcd85173f4f";
          hash = "sha256-aeG65V8KwSsy2dnxJ87f6dAXHBzmJNBXNoSEsumgpqg=";
        };
        patches = [ ];
        mesonFlags = old.mesonFlags ++ [ "-Dcheck-gl-errors=false" ];
      });

  qemu =
    (pkgs.qemu.override {
      inherit libepoxy virglrenderer;
      hostCpuTargets = [ "aarch64-softmmu" ];
      openGLSupport = true;
      virglSupport = true;
      rutabagaSupport = false;
      spiceSupport = false;
      smartcardSupport = false;
      enableDocs = false;
      libgbm = null;
      libdrm = null;
    }).overrideAttrs
      (old: {
        version = "10.0.12-utm";
        src = fetchurl {
          url = "https://github.com/utmapp/qemu/releases/download/v10.0.12-utm/qemu-10.0.12-utm.tar.xz";
          hash = "sha256-fJYFKQs0FS3ruELpZaVdLk+7pHk+U2q2d7QCfl3Auho=";
        };
        # Its HVF code uses macOS 15's interrupt controller API.
        buildInputs = old.buildInputs ++ [ (pkgs.darwinMinVersionHook "15.0") ];
        patches = [
          # The fixes UTM applies on top of its own release.
          (fetchurl {
            url = "https://raw.githubusercontent.com/utmapp/UTM/d1a889ad582d6fc6f2214fef952286c93d47449c/patches/qemu-10.0.12-utm.patch";
            hash = "sha256-s9mTHWCZoDQDGoG92d4J1xGxhSXWSCAfNIMGUWrLYAI=";
          })
        ]
        # For a newer QEMU than this one.
        ++ lib.filter (p: !(lib.hasInfix "fix-tls-tests-without-tasn1" (toString p))) old.patches;
      });
in
{
  inherit
    angle
    libepoxy
    virglrenderer
    qemu
    ;
}
