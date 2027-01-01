# The guest's Mesa for macos-run-as-vm.sh --graphics=zink, used by manzanix's "vm"
# specialisations: Zink (OpenGL on Vulkan) and Venus, which sends the Vulkan
# calls to the Mac.
{
  lib,
  callPackage,
  fetchpatch,
  mesa,
  vulkan-loader,
}:

(callPackage ./vm-mesa.nix {
  mesa = mesa.override {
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
  };
}).overrideAttrs
  (old: {
    patches = [
      # Venus offers dma-buf memory only if the host has dma-bufs, which a
      # Mac does not, and Zink needs it. This shares shm instead, together
      # with patches/vm-virglrenderer-shm-sharing.patch on the host.
      (fetchpatch {
        url = "https://gitlab.freedesktop.org/willieabrams/mesa/-/commit/5d5a529393247cc8c5b6faf421e7d20912852d1a.patch";
        hash = "sha256-exgHYaygGkNC0oq39wXAcZCx2uR/GuJYVnAmV2g1RjA=";
      })
    ];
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
      patchelf --add-rpath ${vulkan-loader}/lib $out/lib/libgallium*.so
    '';
  })
