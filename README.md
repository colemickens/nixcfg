# nixcfg

*Nix rules everything around me*

My NixOS and macOS systems, Home Manager configuration, and installer images
live in one [flake](flake.nix). I use [Determinate Nix](https://docs.determinate.systems/determinate-nix/),
[Home Manager](https://github.com/nix-community/home-manager), and
[sops-nix](https://github.com/Mic92/sops-nix) for encrypted secrets.

## Machines

| Host | Platform | Configuration |
| --- | --- | --- |
| [zeph](hosts/zeph/configuration.nix) | `x86_64-linux` | ASUS Zephyrus G14, Biri by default |
| [raisin](hosts/raisin/configuration.nix) | `x86_64-linux` | Headless Lenovo Yoga Slim 7 Pro running Syncthing and Tailscale |
| [manzanix](hosts/manzanix/configuration.nix) | `aarch64-linux` | Apple silicon running NixOS with Aurora, Biri by default |
| [manzana](darwinConfigs/manzana/configuration.nix) | `aarch64-darwin` | macOS managed by [nix-darwin](https://github.com/nix-darwin/nix-darwin) |
| [jupitertwo](hosts/jupitertwo/cross.nix) | `riscv64-linux` | SpacemiT K3 Pico-ITX, cross-compiled on `x86_64-linux` |

## Build and check

Run these from the repo root. Building a system needs a builder for its build
platform. You can evaluate the configuration locally before building it.

```sh
nix eval --raw .#nixosConfigurations.zeph.config.nixcfg.desktop.session
nix build .#toplevels.zeph
nix build .#darwinConfigurations.manzana.system
nix build .#toplevels.jupitertwo
nix flake check --all-systems --no-build
```

`toplevels.<host>` is shorthand for
`nixosConfigurations.<host>.config.system.build.toplevel`. The flake reuses those
derivations for native Linux checks. [CI](.github/workflows/build.yaml) also
checks Manzana and the [VM](#manzanix-in-a-vm)'s QEMU and KosmicKrisp on macOS,
and Manzanix's FEX Mesa package on x86-64 Linux.
[The RISC-V workflow](.github/workflows/risky.yaml) builds JupiterTwo and the
installer system separately.

The flake exports `pkgs.<system>`, `pkgsUnfree.<system>`, and `formatter.<system>`
for both native Linux platforms and Apple silicon macOS. To format a file, run
`nix fmt -- flake.nix`.

## Installer images

```sh
nix build .#extra.x86_64-linux.installer-iso
nix build .#extra.aarch64-linux.installer-iso
nix build .#extra.riscv64-linux.installer-sdimage
```

Use `extra.<system>.installer` to build just the installer system closure.
The two ISOs share [iso.nix](images/installer/iso.nix). The [K3 SD card image](images/installer/configuration-sdcard-riscv64.nix)
uses the same cross-compilation settings as JupiterTwo.

These are personal recovery images. Review the [installer defaults](images/installer/configuration-base.nix)
and [user account](profiles/user-cole.nix) before using them elsewhere. They
include console autologin, my authorized SSH public keys, and an interactive
Tailscale login.

## Manzanix in a VM

[macos-run-as-vm.sh](hosts/manzanix/macos-run-as-vm.sh) boots Manzanix's real
install in QEMU, from macOS on the same Mac:

```sh
hosts/manzanix/macos-run-as-vm.sh --dry-run  # only check, and print the command
hosts/manzanix/macos-run-as-vm.sh
hosts/manzanix/macos-run-as-vm.sh --session=nourish  # instead of Biri
```

**The VM writes to the real `/boot` and root partitions.** It gets a throwaway
copy of the ESP, so pass `--esp-rw` before running `nixos-rebuild switch` or
`boot` in it. It cannot reach the macOS partitions.

`--graphics` sets how the guest draws:

- `zink`, the default: Vulkan and OpenGL 4.6 on the Mac's GPU
- `software`: no acceleration, for when `zink` doesn't work
- `ramfb`: a basic framebuffer, for generations without `virtio_gpu` in the initrd

With `zink` you can resize the window to any shape, and niri changes its
resolution to match about a second later. That needs its output on
`mode auto`, the default; a fixed `mode` is scaled to fit instead.

Trackpad gestures also work in the VM with `zink`. macOS uses swipes of three or
more fingers itself, so allow your terminal to control the whole Mac in System
Settings > Privacy & Security > System & App Protection Override. In Rex, that
is its `Rex Server.app`. While the pointer is in the VM's window, only the VM
then gets them. The same goes for Cmd-Tab and other macOS shortcuts.

| Keys | |
| --- | --- |
| Ctrl-Option-G | give the keyboard, mouse and gestures back to macOS, until you click in the window or return to it |
| Ctrl-Option-F | enter or leave fullscreen, which also covers the area beside the notch |

In fullscreen, hold the pointer against the top edge for a moment to get the
Mac's menu bar and the window's title bar. After Ctrl-Option-G they appear at
once, and so does the Dock. Fullscreen stays in the current space.

`zink` also shares the clipboard both ways, for text only. The VM gets anything
you copy on the Mac right away, passwords included.

Sound works with `zink` too, on the Mac's default output. The VM has no
microphone.

The [games drive](#manzanix-games-drive) is attached if it is plugged in when the
VM starts. Plugging it in later has no effect on a running VM.

[vm-usb.nu](hosts/manzanix/vm-usb.nu) passes USB devices through while the VM
runs. Without an ID, `attach` and `detach` let you pick a device:

```sh
hosts/manzanix/vm-usb.nu list
hosts/manzanix/vm-usb.nu attach 1234:5678
hosts/manzanix/vm-usb.nu detach 1234:5678
```

`macos-run-as-vm.sh --help` explains the rest. That script only works on this
Mac: it looks for the partitions by UUID.

## Manzanix games drive

An external drive for Steam games mounts at `/mnt/games` when it is plugged in,
natively or [in the VM](#manzanix-in-a-vm). Manzanix boots normally without it.
See [games-drive.nix](hosts/manzanix/games-drive.nix).

To format one, from Linux. **This erases `/dev/sdX`**, so check the name with
`lsblk` first. The partition and the filesystem must both be named
`manzanix-games`:

```sh
nix shell nixpkgs#gptfdisk nixpkgs#e2fsprogs
sudo sgdisk --zap-all -n 1:0:0 -t 1:8300 -c 1:manzanix-games /dev/sdX
sudo mkfs.ext4 -m 0 -L manzanix-games /dev/sdX1  # nvme0n1p1 style for NVMe
sudo chown cole: /mnt/games                      # once it has mounted
```

Then add `/mnt/games` in Steam > Settings > Storage. Close Steam and run
`sudo umount /mnt/games` before unplugging the drive.

## Where to make changes

- [hosts/](hosts/) contains NixOS hardware, filesystems, services, and profile
  selections. The `hosts` set in [flake.nix](flake.nix) lists the target systems
  and any overrides to the usual `hosts/<name>/configuration.nix` path.
- [profiles/](profiles/) composes the shared NixOS configuration.
  [Core](profiles/core.nix) sets up the user, Home Manager, and base services.
  [Interactive](profiles/interactive.nix) adds shells and CLI tools.
  [GUI](profiles/gui.nix) adds the desktop and graphical applications.
  Hosts can also import `addon-*.nix` profiles for development tools, gaming,
  laptop support, and hardware-specific fixes.
- [mixins/](mixins/) configures individual programs and services. Some, like
  [Mitos](mixins/mitos.nix) and [Jujutsu](mixins/jujutsu.nix), are shared with macOS.
- [darwinConfigs/](darwinConfigs/) contains the nix-darwin system and imports
  [Cole's Home Manager configuration](homeManagerConfigs/cole/default.nix).
- [secrets/](secrets/) holds encrypted secrets and the [SOPS helper](secrets/util.sh).
- [main.nu](main.nu) contains my `selfup`, `deploy`, and `darwinup` commands.
  [misc/](misc/) holds one-off scripts.

### Desktop sessions

`nixcfg.desktop.session` selects one of `cosmic`, `biri`, `tidewm`, or `nourish`.
The GUI profile defaults to Biri. Biri and TideWM both use GPUI Shell; Nourish has
its own shell, and keeps its settings in `~/.config/y5.compositor`, not in this repo.
Use `lib.mkDefault` for a host preference so each specialisation can override it.
For example, this boots into Biri and offers two alternatives in the boot menu:

```nix
nixcfg.desktop.session = lib.mkDefault "biri";
specialisation = {
  cosmic.configuration.nixcfg.desktop.session = "cosmic";
  tidewm.configuration.nixcfg.desktop.session = "tidewm";
};
```
