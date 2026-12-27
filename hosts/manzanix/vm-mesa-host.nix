# KosmicKrisp (Vulkan on Metal), the Mac's half of macos-run-as-vm.sh --graphics=zink.
# virglrenderer runs the guest's Vulkan calls on it.
{ callPackage }:

(callPackage ./vm-mesa.nix { }).overrideAttrs {
  patches = [
    ./patches/vm-kosmickrisp-rgb32.patch
    ./patches/vm-kosmickrisp-linear-input-attachments.patch
  ];
}
