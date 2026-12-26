# Mesa for macos-run-as-vm.sh --zink: desktop OpenGL in the guest, as Zink
# (guest) -> Venus (guest) -> virglrenderer (this Mac) -> KosmicKrisp -> Metal.
#
# On macOS this is the KosmicKrisp driver; on Linux, the guest's Mesa, which
# manzanix's "vm" specialisation uses.
# Both come from osmates' branch of Mesa's main, which adds what Zink misses in
# KosmicKrisp: transform feedback (Mesa !44928), fillModeNonSolid, custom
# border colors for Zink, and the linear dma-buf modifier.
{ pkgs }:
let
  inherit (pkgs) lib;

  overrides = {
    version = "27.0.0-devel-osmates-2026-12-20";
    src = pkgs.fetchFromGitHub {
      owner = "osmates";
      repo = "mesa";
      rev = "358b57a77b6ebd738984e8ec3061f6a431d53ad6";
      hash = "sha256-yWFN3UStT3xhUjw2tKHwnX2HO2yVEBBfhs35yJbnjEo=";
    };
  };

  # nixpkgs' opencl.patch, which no longer applies to meson.options.
  clangLibdir = ''
    substituteInPlace meson.build --replace-fail \
      "llvm_libdir = dep_llvm.get_variable(cmake : 'LLVM_LIBRARY_DIR', configtool: 'libdir')" \
      "llvm_libdir = get_option('clang-libdir')"
    echo "option('clang-libdir', type : 'string', value : ''')" >> meson.options
  '';
in
if pkgs.stdenv.hostPlatform.isDarwin then
  pkgs.mesa.overrideAttrs (
    old:
    overrides
    // {
      patches = [
        ./vm-kosmickrisp-rgb32.patch
        ./vm-kosmickrisp-linear-input-attachments.patch
      ];
      postPatch = (old.postPatch or "") + clangLibdir;
    }
  )
else
  (pkgs.mesa.override {
    galliumDrivers = [
      "llvmpipe"
      "virgl"
      "zink"
    ];
    vulkanDrivers = [
      "swrast"
      "virtio"
    ];
    vulkanLayers = [ "device-select" ];
  }).overrideAttrs
    (
      old:
      overrides
      // {
        patches = [
          # Venus offers dma-buf memory only if the host has dma-bufs, which a
          # Mac does not, and Zink needs it. This shares shm instead, together
          # with vm-virglrenderer-shm-sharing.patch on the host.
          (pkgs.fetchpatch {
            url = "https://gitlab.freedesktop.org/willieabrams/mesa/-/commit/5d5a529393247cc8c5b6faf421e7d20912852d1a.patch";
            hash = "sha256-exgHYaygGkNC0oq39wXAcZCx2uR/GuJYVnAmV2g1RjA=";
          })
        ];
        postPatch = old.postPatch + clangLibdir;
        # Only the drivers: no OpenCL, Rust or cross-compiling tools.
        outputs = [ "out" ];
        mesonFlags =
          lib.filter (
            f:
            !(lib.any (o: lib.hasPrefix "-D${o}=" f) [
              "amdgpu-virtio"
              "freedreno-kmds"
              "gallium-rusticl"
              "gallium-rusticl-enable-drivers"
              "install-mesa-clc"
              "install-precomp-compiler"
              "intel-rt"
              "teflon"
              "tools"
            ])
          ) old.mesonFlags
          ++ [ "-Dintel-rt=disabled" ];
        postInstall = "";
        postFixup = ''
          for js in $out/share/glvnd/egl_vendor.d/*.json; do
            substituteInPlace "$js" --replace-fail '"libEGL_' '"'"$out/lib/libEGL_"
          done
          for js in $out/share/vulkan/{im,ex}plicit_layer.d/*.json; do
            [ -e "$js" ] || continue
            substituteInPlace "$js" --replace '"libVkLayer_' '"'"$out/lib/libVkLayer_"
          done
          patchShebangs --host --update $out/bin/*
          # So Zink can find libvulkan.so.
          patchelf --add-rpath ${pkgs.vulkan-loader}/lib $out/lib/libgallium*.so
        '';
      }
    )
