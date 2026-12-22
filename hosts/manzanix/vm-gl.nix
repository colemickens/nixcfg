# QEMU with accelerated guest OpenGL (virgl) on macOS, for macos-run-as-vm.sh.
#
# Guest GL goes through virglrenderer, which renders with OpenGL ES from
# ANGLE (GLES on Metal); QEMU shows the result in an SDL window, whose GLES
# context also comes from ANGLE (-display sdl,gl=es).
#
# nixpkgs builds none of this on darwin: libepoxy has no EGL there, and QEMU
# has neither SDL nor OpenGL. This file patches those in.
{ pkgs }:
let
  inherit (pkgs) lib angle;

  # pkg-config files for ANGLE's EGL and GLES, which libepoxy and its users
  # look up as "egl" and "glesv2".
  angle-pc = pkgs.runCommand "angle-pkg-config" { } ''
    mkdir -p "$out/lib/pkgconfig"
    cat > "$out/lib/pkgconfig/egl.pc" <<PC
    Name: egl
    Description: ANGLE EGL
    Version: 1.5
    Cflags: -I${angle}/include
    Libs: -L${angle}/lib -lEGL
    PC
    cat > "$out/lib/pkgconfig/glesv2.pc" <<PC
    Name: glesv2
    Description: ANGLE OpenGL ES
    Version: 3.0
    Cflags: -I${angle}/include
    Libs: -L${angle}/lib -lGLESv2
    PC
  '';

  libepoxy = pkgs.libepoxy.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./libepoxy-darwin-angle.patch ];
    # Load ANGLE by absolute path: nothing else provides EGL on macOS.
    postPatch = (old.postPatch or "") + ''
      substituteInPlace src/dispatch_common.c \
        --replace-fail '"libEGL.dylib"' '"${angle}/lib/libEGL.dylib"' \
        --replace-fail '"libGLESv1_CM.dylib"' '"${angle}/lib/libGLESv1_CM.dylib"' \
        --replace-fail '"libGLESv2.dylib"' '"${angle}/lib/libGLESv2.dylib"'
    '';
    mesonFlags = (lib.filter (f: !(lib.hasPrefix "-Degl=" f)) old.mesonFlags) ++ [ "-Degl=yes" ];
    propagatedBuildInputs = (old.propagatedBuildInputs or [ ]) ++ [ angle-pc ];
    # epoxy/egl.h includes ANGLE's EGL/eglplatform.h, so every user needs it.
    postFixup = (old.postFixup or "") + ''
      substituteInPlace "$dev/lib/pkgconfig/epoxy.pc" \
        --replace-fail 'Cflags: -I''${includedir}' 'Cflags: -I''${includedir} -I${angle}/include'
    '';
    # The tests need a GL context, which the build sandbox does not have.
    doCheck = false;
  });

  virglrenderer = (pkgs.virglrenderer.override { inherit libepoxy; }).overrideAttrs (old: { });

  qemu = (pkgs.qemu.override {
    inherit libepoxy virglrenderer;
    hostCpuTargets = [ "aarch64-softmmu" ];
    sdlSupport = true;
    openGLSupport = true;
    virglSupport = true;
    rutabagaSupport = false;
    # Linux-only buffer sharing; QEMU's virgl path for GL does not need it.
    libgbm = null;
    libdrm = null;
  }).overrideAttrs (old: { });
in
{
  inherit angle angle-pc libepoxy virglrenderer qemu;
}
