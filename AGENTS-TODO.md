# AGENTS-TODO

Reminders for coding agents working in this repo. Check whether an item can be
resolved when you touch related code or update `flake.lock`. Delete the item in
the same commit that resolves it.

## Unpin `biri`

- **Added**: 2026-12-22
- **Where**: `biri.url` in `flake.nix`, pinned to `837fc2914314b7c7a243615ea5b5d22e44e4f20e`
  (2026-12-15), the last rev that passed CI here.
- **Why**: `3699f453` (2026-12-21) fails to evaluate, which breaks the `zeph`
  and `manzanix` toplevels:

  > Cannot find Git revision 'a2890463af474e4ec3f0037d54d53caba2b9f38b' in ref
  > 'refs/heads/main' of repository 'https://github.com/PolyMeilex/libdisplay-info-rs'

  biri's `Cargo.lock` now takes `libdisplay-info` from a git commit that is not
  on that repo's `main` branch, and biri's `flake.nix` fetches git dependencies
  with `cargoLock.allowBuiltinFetchGit`, which only looks on `main`.
- **Undo when** any of these is true:
  - biri's `Cargo.lock` takes `libdisplay-info` from crates.io again
  - `a2890463` (or whichever rev biri uses by then) is on
    `libdisplay-info-rs`'s `main`
  - biri's `flake.nix` uses `cargoLock.outputHashes` for it
- **Test** without changing any files:

  ```sh
  nix eval --raw --no-write-lock-file --override-input biri github:barrulus/biri \
    .#nixosConfigurations.zeph.config.system.build.toplevel.drvPath
  ```

  Repeat for `manzanix`.
- **How to undo**: set `biri.url` back to `github:barrulus/biri`, remove the
  comment above it, run `nix flake update biri`, and delete this item.

## Drop manzanix's virglrenderer pin and QEMU patches

- **Added**: 2026-12-24
- **Where**: `hosts/manzanix/vm-metal.nix`, used by
  `macos-run-as-vm.sh --metal` and `--venus`.
- **Why**: nixpkgs' virglrenderer 1.3.0 lacks macOS venus support, so it is
  pinned to upstream commit `0ac77b27`, with `venus-protocol` v1.1.3 beside it.
  QEMU takes four patches from `Benehiko/vee` that are not upstream:
  `cocoa-gl`, `venus-blob-alignment`, `hvf-blob-subregion` and
  `display-pacing`. They are written for QEMU 11.1.4.
- **Undo when**:
  - virglrenderer: nixpkgs-unstable has a release newer than 1.3.0 that
    includes `0ac77b27`
  - each QEMU patch: nixpkgs-unstable's QEMU has that change
- **Also check** when `flake.lock` moves QEMU to a new version: the remaining
  patches must still apply. If not, take newer ones from `Benehiko/vee`.
- **Test**: build `qemu` from `vm-metal.nix` (CI can do it), then boot with
  `--metal` and with `--venus`.
- **How to undo**: remove the `virglrenderer` override's `version`, `src`,
  `patches`, `postPatch` and `nativeBuildInputs` along with `venus-protocol`
  (keep `libepoxy`, `vulkanSupport` and `check-gl-errors`), or the QEMU patch's
  `qemuPatch` line. Delete this item once both are gone.

## Drop manzanix's experimental Mesa for Zink

- **Added**: 2026-12-24
- **Where**: `hosts/manzanix/vm-zink.nix` and
  `vm-virglrenderer-shm-sharing.patch` (applied in `vm-metal.nix`), used by
  `macos-run-as-vm.sh --zink`; `zink-run`
  in manzanix's `environment.systemPackages`.
- **Why**: OpenGL in the VM needs Zink on Venus on KosmicKrisp, and Mesa 26.3.2
  lacks parts of that. Mesa is pinned to `358b57a7` of `osmates/mesa`'s
  `osmates` branch, plus `5d5a5293` from `willieabrams/mesa` in the guest.
- **Undo when** nixpkgs-unstable's Mesa and virglrenderer have all of these:
  - KosmicKrisp: `VK_EXT_transform_feedback` (Mesa !44928),
    `fillModeNonSolid` (!47642), and custom border colors without
    `MESA_KK_EXPERIMENTAL`
  - Venus offers `VK_KHR_external_memory_fd` on a macOS host
  - virglrenderer !1704 (tiled images)
- **Test**: boot with `--zink` and run `zink-run ghostty` in the guest
  (`zink-run` is what `vm-zink.nix` builds on Linux). `zink-run eglinfo -B`
  should name Zink, not llvmpipe.
- **How to undo**: delete the two files, `kosmickrispZink` and the patch line in
  `vm-metal.nix`, `zink-run` in `configuration.nix`, and `--zink` in the
  script. Delete this item.
