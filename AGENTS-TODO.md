# AGENTS-TODO

Reminders for coding agents working in this repo. Check whether an item can be
resolved when you touch related code or update `flake.lock`. Delete the item in
the same commit that resolves it.

## Unpin `longshot-builder` from our rebase of PR #2692

- **Added**: 2026-12-29
- **Where**: `pkgs/longshot-builder/default.nix`, pinned to a commit on the
  `colemickens/arm64-upstream-rebase` branch of
  https://github.com/colemickens/Longshot, used on `aarch64-linux` via
  `profiles/addon-gaming.nix`.
- **Why**: upstream Longshot `main` and `LongshotLauncher` releases only
  support `x86_64` on Linux.
  https://git.magicbean.dev/MagicBeanDev/Longshot/pulls/2692 adds native AArch64
  Linux support (Apple M5, 16 KB pages, Borealis), but its head on 2026-12-31,
  `4858dbbb1e750e08afca09f922cd66d4669a2c56`, does not compile on `aarch64`.
  Our branch is that commit rebased on `main`, with build and test fixes.
- **Undo when** PR #2692 is merged into `MagicBeanDev/Longshot`'s `main` (or
  upstream ships native `aarch64-linux` releases).
- **How to undo**: update `pkgs/longshot-builder/default.nix` to a tagged release
  on `main` (or switch `profiles/addon-gaming.nix` to an official `aarch64`
  launcher release if one exists), and delete this item.

## Unpin `nh`

- **Added**: 2026-12-28
- **Where**: `nh.url` in `flake.nix`, pointed to
  `github:nix-community/nh/pull/924/head`.
- **Why**: `nh os switch` and `nh os boot` called `switch-to-configuration boot`
  on the active specialisation instead of the base system closure, which caused
  `install-grub.pl` to write the specialisation (e.g. `vm` on `manzanix`) as
  GRUB's default boot entry. Fixed by
  https://github.com/nix-community/nh/pull/924.
- **Undo when** https://github.com/nix-community/nh/pull/924 is merged into
  `nix-community/nh`'s default branch.
- **How to undo**: set `nh.url` back to `github:nix-community/nh`, remove the
  comment above it, run `nix flake update nh`, and delete this item.

## Drop the `cosmic-ext-ctl` fix on `colemickens/nixos-unstable`

- **Added**: 2026-12-26
- **Where**: `cosmic-ext-ctl: disable tests` on the `colemickens/nixos-unstable`
  branch of `colemickens/nixpkgs`, not in this repo.
- **Why**: `cosmic-ext-ctl`'s tests fail on Rust 1.100, so the graphical Linux
  hosts do not build without it. No upstream PR as of 2026-12-26.
- **Undo when** upstream `nixos-unstable` builds `cosmic-ext-ctl`.
- **How to undo**: drop the commit while rebasing the branch onto upstream
  `nixos-unstable`, run `nix flake update nixos-unstable` here, and delete this
  item.

## Re-enable the `cosmic` specialisations

- **Added**: 2026-12-27
- **Where**: `specialisation` in `hosts/manzanix/configuration.nix` and
  `hosts/zeph/configuration.nix`.
- **Why**: Aurora patches libinput, so `cosmic-comp`, `cosmic-viewer` and
  `cosmic-workspaces-epoch` are not in cache.nixos.org for manzanix, and CI
  takes very long to compile them. zeph does not use Aurora; its entry is off
  too so that COSMIC is either on or off everywhere.
- **Undo when** the wait is acceptable, or manzanix's `cosmic` can use nixpkgs'
  cached COSMIC packages (built with unpatched libinput).
- **How to undo**: uncomment the line in both files and delete this item.

## Remove the sshd override from nixos-aurora

- **Added**: 2026-12-27
- **Where**: `aurora.openssh.startAtBoot` in `hosts/manzanix/configuration.nix`.
- **Why**: `modules/aurora.nix` in `colemickens/nixos-aurora` forces `sshd` and
  `sshd-keygen` not to start at boot, even on a host that sets
  `services.openssh.enable = true`, as `mixins/sshd.nix` does. In Cole's words:
  "fuck that shit".
- **Undo when** nixos-aurora no longer does that. Remove it there: the
  `wantedBy = lib.mkForce [ ]` lines for both services, the `startAtBoot` option,
  and the firewall service, docs and checks that go with them. Aurora's images
  still need SSH off by default, so stop them enabling it instead.
- **How to undo**: update `aurora` in `flake.lock`, remove the `startAtBoot`
  line, check that `systemd.services.sshd.wantedBy` for manzanix still has
  `multi-user.target`, and delete this item.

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

## Drop manzanix's separate `virtio_rtc` module

- **Added**: 2027-01-01
- **Where**: `boot.extraModulePackages` in `hosts/manzanix/vm.nix`, and the
  `colemickens/virtio-rtc` branch of `colemickens/nixos-aurora`, which is part of
  its `colemickens/main`.
- **Why**: Aurora's prebuilt kernel lacks `CONFIG_VIRTIO_RTC`, and changing its
  config in Nix compiles the whole kernel instead. Not proposed upstream yet.
- **Undo when** `kernel/config` in `aurora-silicon/nixos-aurora` has
  `CONFIG_VIRTIO_RTC=m` and `CONFIG_VIRTIO_RTC_PTP=y`. That config comes from
  `aurora-silicon/linux`.
- **How to undo**: remove the line in `vm.nix`, drop the branch from the merge,
  and delete this item.

## Drop manzanix's VMDK patch for QEMU

- **Added**: 2026-12-30
- **Where**: `hosts/manzanix/patches/vm-qemu-vmdk-flat-parallel.patch`, applied
  in `vm-qemu.nix`. Only `--graphics=zink` uses that QEMU.
- **Why**: QEMU's VMDK driver handles one request at a time, even for the flat
  VMDK that `macos-run-as-vm.sh` makes, which needs no locking. No upstream
  report or fix found as of 2026-12-30.
- **Undo when** `vmdk_co_preadv()` in nixpkgs-unstable's QEMU no longer holds
  `s->lock` while it reads a flat extent.
- **Also check** when `flake.lock` moves QEMU to a new version: the patch must
  still apply, and flat extents must still have nothing for the lock to protect.
- **Don't add iothreads** to that disk without more testing. With three of them,
  killing QEMU sometimes lost the newest synced rename, with or without the
  patch.
- **How to undo**: remove the patch and its line in `vm-qemu.nix`, and delete
  this item.

## Drop manzanix's fix for QEMU crashing as it exits

- **Added**: 2026-12-30
- **Where**: `hosts/manzanix/patches/vm-qemu-cocoa-quit-crash.patch`, applied in
  `vm-qemu.nix`. Only `--graphics=zink` uses that QEMU.
- **Why**: QEMU's window still gets events after its cleanup has freed the
  keyboard state, so an event at that moment crashed it. QEMU's master still had
  the bug on 2026-12-30. Not reported by us.
- **Undo when** `ui/cocoa.m` in nixpkgs-unstable's QEMU no longer uses `kbd`
  after `cocoa_display_cleanup()` has freed it.
- **How to undo**: remove the patch and its line in `vm-qemu.nix`, and delete
  this item.

## Drop manzanix's patch for giving VM memory back to macOS

- **Added**: 2026-12-31
- **Where**: `hosts/manzanix/patches/vm-qemu-hvf-discard-ram.patch`, applied in
  `vm-qemu.nix`. Only the balloon device in `macos-run-as-vm.sh` uses it, which
  `AURORA_VM_BALLOON=0` leaves out.
- **Why**: QEMU discards guest memory with `madvise(MADV_DONTNEED)`, which frees
  nothing on macOS. Not reported by us.
- **Undo when** nixpkgs-unstable's QEMU frees discarded guest memory on macOS.
- **Also check** when `flake.lock` moves QEMU to a new version: the patch must
  still apply, and `hvf_set_phys_mem()` must still map memory the same way, as
  the patch maps parts of it again. A mistake there can corrupt the guest's
  memory, and so its real disk: test with a disposable guest first.
- **How to undo**: remove the patch and its line in `vm-qemu.nix`, and delete
  this item.

## Drop the patch to Nourish's smithay

- **Added**: 2027-01-01
- **Where**: `pkgs/nourish/linear-scanout.patch`, applied in
  `pkgs/nourish/default.nix`.
- **Why**: virtio-gpu does not support modifiers, and Nourish's Vulkan renderer
  needs them, so in manzanix's VM it exited with `NoSupportedPlaneFormat`. The
  patch makes its bundled smithay use linear buffers there. Not reported by us.
- **Undo when** Nourish starts without it in the VM, with
  `"renderer": "vulkan"`.
- **Also check** when `flake.lock` moves Nourish: the patch must still apply.
- **How to undo**: remove the patch and its line in `default.nix`, and delete
  this item.

## Drop the display scaling patch for Nourish

- **Added**: 2027-01-01
- **Where**: `pkgs/nourish/display-scale.patch`, applied in
  `pkgs/nourish/default.nix`.
- **Why**: Nourish always uses scale 1, so its menus are tiny on a HiDPI screen.
  The patch adds `outputs_scale` to `~/.config/y5.compositor/preferences.json`
  (read at startup, for all outputs), and scales windows, the cursor and
  Nourish's own menus by it. Not reported by us.
- **Undo when** Nourish has its own display scale setting.
- **Also check** when `flake.lock` moves Nourish: the patch must still apply, and
  new menus must place themselves in UI pixels (`ui_size`), or they end up off
  screen at scale 2.
- **How to undo**: remove the patch and its line in `default.nix`, set the scale
  the new way, and delete this item.

## Drop the patch that makes Nourish ask before sharing images

- **Added**: 2027-01-01
- **Where**: `pkgs/nourish/only-share-images-when-supported.patch`, applied in
  `pkgs/nourish/default.nix`.
- **Why**: picking a shader that needs the composited scene, such as
  `mp-grayscale`, crashed Nourish in manzanix's VM. Nourish creates that image as
  an exportable `OPAQUE_FD` image without asking whether the driver can do that.
  Venus says it can't, but lets the image be created. The host can't give it
  memory, and Metal then times out on the work that draws into it. Not reported
  by us.
- **Undo when** Nourish checks `vkGetPhysicalDeviceImageFormatProperties2` itself
  before it exports `content`.
- **How to undo**: remove the patch and its line in `default.nix`, and delete
  this item.

## Drop the patches for a dead render server in manzanix's VM

- **Added**: 2027-01-01
- **Where**: `hosts/manzanix/patches/`: `vm-virglrenderer-dead-server.patch` and
  `vm-qemu-virgl-fence-errors.patch`, applied in `vm-qemu.nix`, and
  `vm-kosmickrisp-log-device-lost.patch`, applied in `vm-mesa-host.nix`. Only
  `--graphics=zink` uses them.
- **Why**: when a guest program loses its GPU device, its `virgl_render_server`
  exits. virglrenderer didn't notice that on macOS, so the program waited forever.
  For a compositor, that is a frozen desktop. The patches make virglrenderer
  notice, and print Metal's reason in the VM's terminal. Not reported by us.
- **Undo when** virglrenderer asks for `POLLHUP` in `src/proxy/` itself. The other
  two are only nice to have.
- **How to undo**: remove the patches and their lines in `vm-qemu.nix` and
  `vm-mesa-host.nix`, and delete this item.

## Find out what uses up QEMU's open files on manzanix

- **Added**: 2027-01-01
- **Where**: `hosts/manzanix/patches/vm-qemu-darwin-nofile.patch`, applied in
  `vm-qemu.nix`, and `with_fd_log` in `macos-run-as-vm.sh`. Only
  `--graphics=zink` uses that QEMU; the log is kept in every mode.
- **Why**: on 2026-12-31 QEMU ran out of open files and logged 1941 errors about
  `libiconv_std.dylib` (`errno=24`). The cause is not known. Suspects are the
  guest's GPU memory and its network connections, which each hold a file open.
  QEMU limits itself to 10240 files on macOS. The patch raises that to
  `kern.maxfilesperproc`, which could also hide a leak. Not reported by us.
- **Check** `~/.local/state/manzanix-vm/open-files.log` after the VM has been
  used for games. `PSXSHM` or `REG` growing points to GPU memory, `IPv4` or
  `IPv6` to the network. Steady growth is a leak to fix; spikes are just use.
- **Undo when** the cause is known and fixed, for the log. For the patch, when
  nixpkgs-unstable's QEMU allows more than `OPEN_MAX` files on macOS, or when
  the log shows that the VM stays far below 10240.
- **How to undo**: remove the patch and its line in `vm-qemu.nix`, remove
  `with_fd_log` and `fd_log` from the script, and delete this item.

## Drop manzanix's virglrenderer pin and QEMU patches

- **Added**: 2026-12-24
- **Where**: `hosts/manzanix/vm-qemu.nix`, used by `macos-run-as-vm.sh --graphics=zink`.
- **Why**: nixpkgs' virglrenderer 1.3.0 lacks macOS venus support, so it is
  pinned to upstream commit `0ac77b27`, with `venus-protocol` v1.1.3 beside it.
  QEMU takes three patches from `Benehiko/vee` that are not upstream:
  `cocoa-gl`, `display-pacing` and `hvf-blob-subregion`. The last is our own
  copy, `patches/vm-qemu-hvf-blob-subregion.patch`, because vee's needs
  `venus-blob-alignment` under it, which only guest kernels with 4K pages need.
  They are written for QEMU 11.1.4, and also apply to 11.1.2, which
  `nixpkgs-unstable` is locked to. Six more are ours:
  `vm-qemu-shm-scanout.patch`, on top of it `vm-qemu-metal-scanout.patch`,
  which ports UTM's way of showing frames without a CPU copy, on top of
  that `vm-qemu-window-shape.patch`, which lets the window take any shape,
  `vm-qemu-touchpad.patch`, which passes trackpad gestures to the guest, on top
  of that `vm-qemu-fullscreen.patch`, which lets fullscreen cover the area
  beside the notch and adds keys to get out of it, and
  `vm-qemu-virtio-snd-release.patch`, which keeps the sound card from getting
  stuck. Not reported by us; no issue found on QEMU's tracker as of 2026-12-28.
- **Undo when**:
  - virglrenderer: nixpkgs-unstable has a release newer than 1.3.0 that
    includes `0ac77b27`
  - each QEMU patch: nixpkgs-unstable's QEMU has that change
    (for `vm-qemu-metal-scanout.patch`, UTM posted its version upstream as an
    RFC: https://patchew.org/QEMU/20251219183853.4426-1-j@getutm.app/)
- **Also check** when `flake.lock` moves QEMU to a new version: the remaining
  patches must still apply. If not, take newer ones from `Benehiko/vee`.
- **Test**: build the `manzanix-vm-qemu` check (CI can do it), then boot with
  `--graphics=zink`.
- **How to undo**: remove the `virglrenderer` override's `version`, `src`,
  `postPatch` and `nativeBuildInputs` along with `venus-protocol` (keep
  `libepoxy`, `vulkanSupport` and `check-gl-errors`), or the QEMU patch's
  `qemuPatch` line. Keep `patches` too until the next item is resolved: it holds
  `vm-virglrenderer-shm-sharing.patch`. Delete this item once both are gone.

## Drop the patch to manzanix's clipboard agent

- **Added**: 2026-12-28
- **Where**: `patches/vm-paprika-vdagent-qemu.patch`, used by
  `hosts/manzanix/vm-clipboard-agent.nix`.
- **Why**: with QEMU's own vdagent, paprika-vdagent is disconnected at once, and
  loses the first copy after the other side copied something. Reported in
  https://github.com/thelicato/paprika-vdagent/issues/1.
  It also guesses the type of copied text, so apps can't paste some of it, such
  as certificates. Reported in
  https://github.com/thelicato/paprika-vdagent/issues/2.
- **Undo when** a paprika-vdagent release works without it.
- **Test**: in the VM, copy on the Mac, then in the VM, then on the Mac again,
  and paste on the other side each time.
- **How to undo**: remove the `patches` line and the patch, and delete this item.

## Drop manzanix's experimental Mesa for Zink

- **Added**: 2026-12-24
- **Where**: `hosts/manzanix/vm-mesa.nix`, `vm-mesa-host.nix`,
  `vm-mesa-guest.nix` and
  `patches/vm-virglrenderer-shm-sharing.patch` (applied in `vm-qemu.nix`), used
  by `macos-run-as-vm.sh --graphics=zink`; the `vm*` specialisations in manzanix's
  `vm.nix`.
- **Why**: OpenGL in the VM needs Zink on Venus on KosmicKrisp, and Mesa 26.3.2
  lacks parts of that. Mesa is pinned to `358b57a7` of `osmates/mesa`'s
  `osmates` branch, plus `5d5a5293` from `willieabrams/mesa` in the guest.
  KosmicKrisp also gets two patches from `fxgl/steamac`,
  `patches/vm-kosmickrisp-*.patch`.
- **Undo when** nixpkgs-unstable's Mesa and virglrenderer have all of these:
  - KosmicKrisp: `VK_EXT_transform_feedback` (Mesa !44928),
    `fillModeNonSolid` (!47642), and custom border colors without
    `MESA_KK_EXPERIMENTAL`
  - Venus offers `VK_KHR_external_memory_fd` on a macOS host
  - virglrenderer !1704 (tiled images)
  - KosmicKrisp: RGB32 texel buffers on the M5, and linear images as input
    attachments
- **Test**: boot with `--graphics=zink` (GRUB picks `vm` by itself), and run `ghostty`.
  `eglinfo -B` should name Zink, not llvmpipe.
- **How to undo**: delete these files and the patch line in `vm-qemu.nix`, use
  nixpkgs-unstable's `mesa` for KosmicKrisp in the script, and drop the
  `manzanix-vm-kosmickrisp` check. Give the `vm*` specialisations
  nixpkgs-unstable's Mesa too, or drop them and GRUB's `extraConfig` if
  the normal system's Mesa is new enough. Delete this item.
