# AGENTS-TODO

Reminders for coding agents working in this repo. Check whether an item can be
resolved when you touch related code or update `flake.lock`. Delete the item in
the same commit that resolves it.

## Unpin `mitos`

- **Added**: 2026-12-26
- **Where**: `mitos.url` in `flake.nix`, pinned to `a99989254c9b99c4041e92db19100241e6e33a1a`
  (2026-12-26), the last rev before the break.
- **Why**: the next commit, `42511f79`, does not compile, which breaks every
  host that installs mitos:

  > error[E0004]: non-exhaustive patterns: `ProviderKind::Completions` not covered

  https://github.com/mitos-editor/mitos/pull/1490 added a `match` over
  `ProviderKind` in `crates/plugins/src/language.rs` without the `Completions`
  variant that https://github.com/mitos-editor/mitos/pull/1537 had just added.
- **Undo when** that `match` covers `ProviderKind::Completions` on mitos's
  `main`.
- **Test** without changing any files:

  ```sh
  nix build --no-link --no-write-lock-file --override-input mitos github:mitos-editor/mitos \
    .#darwinConfigurations.manzana.config.home-manager.users.cole.programs.mitos.package
  ```
- **How to undo**: set `mitos.url` back to `github:mitos-editor/mitos`, remove
  the comment above it, run `nix flake update mitos`, and delete this item.

## Drop the `nixd` cherry-pick

- **Added**: 2026-12-26
- **Where**: `nixd: pin to llvmPackages_21 to fix the build` on the
  `colemickens/nixpkgs-unstable` branch of `colemickens/nixpkgs`, not in this
  repo.
- **Why**: nixd 2.9.4 does not compile against LLVM 23, which breaks `manzana`.
  It is a cherry-pick of https://github.com/NixOS/nixpkgs/pull/606829.
  `colemickens/nixos-unstable` already has that PR from upstream.
- **Undo when** upstream `nixpkgs-unstable` contains
  `147dcafcd236bb70fbdd7a3c763fd767abff8650`.
- **How to undo**: rebase the branch onto upstream `nixpkgs-unstable`, drop the
  cherry-pick if it is still there (it should be empty), run
  `nix flake update nixpkgs-unstable` here, and delete this item.

## Drop the build fixes on `colemickens/nixos-unstable`

- **Added**: 2026-12-26
- **Where**: five commits on the `colemickens/nixos-unstable` branch of
  `colemickens/nixpkgs`, not in this repo.
- **Why**: without them the graphical Linux hosts do not build:
  - `rivalcfg` needs flit-core 3, nixpkgs moved to 4. Cherry-picked from
    https://github.com/NixOS/nixpkgs/pull/607451.
  - `isd` fails nixpkgs' new Python metadata check. Cherry-picked from
    https://github.com/NixOS/nixpkgs/pull/607351.
  - `cosmic-ext-ctl`'s tests fail on Rust 1.100, so the commit disables them.
    No upstream PR as of 2026-12-26.
  - `gnustep-base`, which `unar` needs, does not configure with Clang 23.
    Cherry-picked from https://github.com/NixOS/nixpkgs/pull/607236.
  - `iosevka`, and so `iosevka-comfy`, passes npm a flag it now rejects.
    Cherry-picked from https://github.com/NixOS/nixpkgs/pull/607305.
- **Undo when** upstream `nixos-unstable` builds each package. They can be
  dropped one at a time.
- **How to undo**: drop the commit while rebasing the branch onto upstream
  `nixos-unstable`, run `nix flake update nixos-unstable` here, and delete its
  part of this item.

## Re-enable the `iosevka-comfy` fonts

- **Added**: 2026-12-27
- **Where**: `font.allPackages` in `mixins/_preferences.nix`.
- **Why**: they were not in our binary caches, and building them from source
  is slow and uses a lot of memory. `iosevka-bin` is prebuilt and stays.
- **Undo when** a cache has them for the locked `nixos-unstable`.
- **How to undo**: uncomment the two lines and delete this item.

## Drop the VictoriaTraces changes to the "Nix build farm" dashboard

- **Added**: 2026-12-27
- **Where**: `profiles/addon-trace-uis-dashboard.jq`, and the Jaeger UI 2.14.0
  pin in `profiles/addon-trace-uis.nix`. Details and open problems are in
  [profiles/addon-trace-uis.md](profiles/addon-trace-uis.md).
- **Why**: the dashboard is written for Tempo, and VictoriaTraces lacks parts of
  its API. Newer Jaeger UI releases need `/api/v3`, which it does not serve.
- **Undo when** VictoriaTraces supports what each change works around. They can
  be dropped one at a time:
  - `.95` in quantiles: https://github.com/VictoriaMetrics/VictoriaTraces/issues/327
  - `<<`: https://github.com/VictoriaMetrics/VictoriaTraces/issues/186
  - instant metrics queries: no upstream issue found as of 2026-12-26
- **How to undo**: remove that part of the `.jq` file, or update the Jaeger UI
  pin, then check the panel in Grafana on zeph. Delete this item once nothing is
  left to undo.

## Update `aurora` to fix `lsp-plugins` on `manzanix`

- **Added**: 2026-12-27
- **Where**: the `aurora` input in `flake.lock`, at `5e8c2f16`.
- **Why**: `manzanix` does not build, which fails the aarch64-linux CI. The
  overlay in nixos-aurora patches `lsp-plugins`, and at that rev the patch does
  not apply to 1.2.38:

  > 1 out of 2 hunks FAILED -- saving rejects to file modules/lsp-plugins-loud-comp/src/main/plug/loud_comp.cpp.rej

- **Undo when**: now. `62bce4b` ("lsp-plugins: support 1.2.38") is on
  `colemickens/main` of `colemickens/nixos-aurora`. The `tmp-manzanix-vm-metal`
  branch already has an `aurora` update that includes it.
- **How to undo**: run `nix flake update aurora`, or land that branch, check that
  `manzanix` builds, and delete this item.

## Drop manzanix's virglrenderer pin and QEMU patches

- **Added**: 2026-12-24
- **Where**: `hosts/manzanix/vm-metal.nix`, used by
  `macos-run-as-vm.sh --metal` and `--venus`.
- **Why**: nixpkgs' virglrenderer 1.3.0 lacks macOS venus support, so it is
  pinned to upstream commit `0ac77b27`, with `venus-protocol` v1.1.3 beside it.
  QEMU takes four patches from `Benehiko/vee` that are not upstream:
  `cocoa-gl`, `venus-blob-alignment`, `hvf-blob-subregion` and
  `display-pacing`. They are written for QEMU 11.1.4. A fifth,
  `vm-qemu-shm-scanout.patch`, is ours.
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
  KosmicKrisp also gets two patches from `fxgl/steamac`,
  `vm-kosmickrisp-*.patch`.
- **Undo when** nixpkgs-unstable's Mesa and virglrenderer have all of these:
  - KosmicKrisp: `VK_EXT_transform_feedback` (Mesa !44928),
    `fillModeNonSolid` (!47642), and custom border colors without
    `MESA_KK_EXPERIMENTAL`
  - Venus offers `VK_KHR_external_memory_fd` on a macOS host
  - virglrenderer !1704 (tiled images)
  - KosmicKrisp: RGB32 texel buffers on the M5, and linear images as input
    attachments
- **Test**: boot with `--zink` and run `zink-run ghostty` in the guest
  (`zink-run` is what `vm-zink.nix` builds on Linux). `zink-run eglinfo -B`
  should name Zink, not llvmpipe.
- **How to undo**: delete these files, `kosmickrispZink` and the patch line in
  `vm-metal.nix`, `zink-run` in `configuration.nix`, and `--zink` in the
  script. Delete this item.
