# AGENTS-TODO

Reminders for coding agents working in this repo. Check whether an item can be
resolved when you touch related code or update `flake.lock`. Delete the item in
the same commit that resolves it.

## Unpin `longshot-builder` from PR #2692

- **Added**: 2026-12-29
- **Where**: `pkgs/longshot-builder/default.nix`, pinned to commit
  `8bd637aeeede289903018cc6b54e05fba4a98e57` from
  https://git.magicbean.dev/MagicBeanDev/Longshot/pulls/2692
  (`builder/aarch64-linux`), used on `aarch64-linux` via
  `profiles/addon-gaming.nix`.
- **Why**: upstream Longshot `main` and `LongshotLauncher` releases only
  support `x86_64` on Linux; PR #2692 adds native AArch64 Linux support
  (Apple M5, 16 KB pages, Borealis).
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
