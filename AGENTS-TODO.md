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
