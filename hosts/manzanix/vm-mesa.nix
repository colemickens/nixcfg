# The Mesa behind macos-run-as-vm.sh --graphics=zink, before either side's changes:
# osmates' branch of Mesa's main. It adds what Zink misses in KosmicKrisp:
# transform feedback (Mesa !44928), fillModeNonSolid, custom border colors for
# Zink, and the linear dma-buf modifier.
#
# vm-mesa-host.nix and vm-mesa-guest.nix build on it, so both ends of the VM
# stay on the same version.
{ mesa, fetchFromGitHub }:

mesa.overrideAttrs (old: {
  version = "27.0.0-devel-osmates-2026-12-20";
  src = fetchFromGitHub {
    owner = "osmates";
    repo = "mesa";
    rev = "358b57a77b6ebd738984e8ec3061f6a431d53ad6";
    hash = "sha256-yWFN3UStT3xhUjw2tKHwnX2HO2yVEBBfhs35yJbnjEo=";
  };
  patches = [ ];
  # nixpkgs' opencl.patch, which no longer applies to meson.options.
  postPatch = (old.postPatch or "") + ''
    substituteInPlace meson.build --replace-fail \
      "llvm_libdir = dep_llvm.get_variable(cmake : 'LLVM_LIBRARY_DIR', configtool: 'libdir')" \
      "llvm_libdir = get_option('clang-libdir')"
    echo "option('clang-libdir', type : 'string', value : ''')" >> meson.options
  '';
})
