#!/usr/bin/env bash
# Boot the Aurora (NixOS) install on this Mac's Linux partitions in a QEMU VM
# under macOS, using Hypervisor.framework.
#
# The guest sees one virtual GPT disk, made by nbdkit's partitioning plugin
# from the Aurora partitions alone. It never sees disk0 itself, so the macOS
# partitions cannot be reached from inside the VM. The virtual GPT is built
# fresh on every run and never written to the real disk:
#
#   gpt1-3  1 MiB zero-filled placeholders, so the real partitions keep
#           their real numbers (disk0s4-s6 -> gpt4-6)
#   gpt4    EFI - AUROR  (vfat)        type: EFI System
#   gpt5    AURORA_BOOT  (ext4)        type: Linux filesystem
#   gpt6    root         (LUKS2/btrfs) type: Linux filesystem
#
# gpt4-6 carry the real partitions' PARTUUIDs: Aurora's initrd finds the ESP
# by the PARTUUID m1n1 hands over, and checks root's against
# /boot/omarchy/encrypt.state.
#
# The guest also needs what Apple's boot chain gives it natively. Its kernel
# has no ACPI, so the firmware passes QEMU's device tree instead (acpi=off),
# and the script adds /chosen/asahi,efi-system-partition to that tree, as
# m1n1 does, so the initrd can find the ESP and unlock root.
#
# Writes to gpt5 and gpt6 go straight to the real partitions. gpt4 is a fresh
# copy of the real ESP taken at each start, and the copy's changes are thrown
# away, unless --esp-rw is given; then the real ESP is used. (The plugin opens
# everything read-write, so a copy is the only way to protect the ESP.)
#
# The partitions are found by their GPT partition UUIDs, not by diskNsM
# numbers, which can change. Before starting, the script checks that each one
# is on an internal disk, has the expected type and size, is not mounted by
# macOS, and is not held open by any process; any mismatch aborts.
#
# Usage: macos-run-as-vm.sh [--dry-run] [--esp-rw] [--ramfb | --gl | --metal | --venus | --zink]
#   --dry-run   run every check, print the command, and exit without
#               starting nbdkit or QEMU
#   --esp-rw    give the guest the real ESP instead of a copy (needed for
#               `nixos-rebuild switch` or `boot` in the guest, which
#               reinstalls GRUB and stages this Mac's Stage 2)
#   --ramfb     use a ramfb display instead of virtio-gpu, for generations
#               whose initrd lacks virtio_gpu (the screen goes dark at boot
#               and hides the LUKS prompt)
#   --gl        accelerated guest OpenGL: virtio-gpu-gl (virgl) rendered by
#               ANGLE on Metal, shown in an SDL window (Ctrl-Alt-G releases
#               the mouse); QEMU is built from vm-gl.nix. The guest needs
#               Mesa's virgl driver.
#   --metal     like --gl, but shown in QEMU's own Cocoa window; QEMU is
#               built from vm-metal.nix
#   --venus     --metal plus guest Vulkan: Mesa's venus driver in the guest,
#               KosmicKrisp (Vulkan on Metal) on this Mac
#   --zink      --venus with an experimental KosmicKrisp that has what Zink
#               (OpenGL on Vulkan) needs; pick the "vm" specialisation in
#               GRUB's menu, which works with no other option
#
# Environment: AURORA_VM_MEM (default 8G), AURORA_VM_CPUS (default 4),
#              QEMU (path to a qemu-system-aarch64) and NBDKIT (path to
#              nbdkit); both default to builds from this flake's
#              nixpkgs-unstable, nbdkit with the two patches beside this
#              script (see the nbdkit section below).

set -euo pipefail
set -x

# GPT partition UUIDs of the Aurora partitions (diskutil info: "Disk / Partition UUID").
ESP_PARTUUID="EE46821A-0828-4732-9449-9F6E28C45F15"
BOOT_PARTUUID="B92FD8FF-113F-4732-8CEC-24B555C57BFD"
ROOT_PARTUUID="95EEF5DC-7F70-440D-B2EB-3C0ED7723B49"

# Expected sizes in bytes, as a second guard against picking the wrong partition.
ESP_SIZE=536870912
BOOT_SIZE=1073741824
ROOT_SIZE=172696272896

# Partition type GUIDs for the virtual GPT.
TYPE_RESERVED="8DA63339-0007-60C0-C436-083AC8230908" # Linux reserved
TYPE_ESP="C12A7328-F81F-11D2-BA4B-00A0C93EC93B"

MEM="${AURORA_VM_MEM:-8G}"
CPUS="${AURORA_VM_CPUS:-4}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/manzanix-vm"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

dry_run=0
esp_rw=0
ramfb=0
gl=0
metal=0
venus=0
zink=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=1 ;;
    --esp-rw) esp_rw=1 ;;
    --ramfb) ramfb=1 ;;
    --gl) gl=1 ;;
    --metal) metal=1 ;;
    --venus) venus=1 ;;
    --zink) zink=1 ;;
    -h | --help)
      sed -n '2,/^$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

die() {
  echo "error: $*" >&2
  exit 1
}

[[ "$(uname -s)" == "Darwin" ]] || die "this script is for macOS"
[[ "$(uname -m)" == "arm64" ]] || die "this script expects an Apple Silicon Mac"
[[ "$EUID" -ne 0 ]] || die "run as your user; the script uses sudo only where it must"

plist_get() { # plist_get <key> <device>
  diskutil info -plist "$2" | plutil -extract "$1" raw -o - - 2>/dev/null || true
}

# Print the /dev node of the partition whose GPT UUID is $1, or nothing.
find_partition() {
  local want="$1" dev found=""
  for dev in /dev/disk*s*; do
    [[ "$dev" =~ ^/dev/disk[0-9]+s[0-9]+$ ]] || continue
    if [[ "$(plist_get DiskUUID "$dev")" == "$want" ]]; then
      [[ -z "$found" ]] || die "partition UUID $want matches both $found and $dev"
      found="$dev"
    fi
  done
  echo "$found"
}

# check_partition <name> <partuuid> <size> <expected Content> -> prints /dev node
check_partition() {
  local name="$1" uuid="$2" size="$3" content="$4" dev
  dev="$(find_partition "$uuid")"
  [[ -n "$dev" ]] || die "$name: no partition with UUID $uuid"

  [[ "$(plist_get Internal "$dev")" == "true" ]] || die "$name ($dev): not on an internal disk"
  [[ "$(plist_get WholeDisk "$dev")" == "false" ]] || die "$name ($dev): is a whole disk, not a partition"
  [[ "$(plist_get Size "$dev")" == "$size" ]] ||
    die "$name ($dev): size $(plist_get Size "$dev") != expected $size"
  [[ "$(plist_get Content "$dev")" == "$content" ]] ||
    die "$name ($dev): partition type '$(plist_get Content "$dev")' != expected '$content'"
  [[ -z "$(plist_get MountPoint "$dev")" ]] ||
    die "$name ($dev): mounted by macOS at $(plist_get MountPoint "$dev"); unmount it first (diskutil unmount $dev)"

  echo "$dev"
}

esp_dev="$(check_partition ESP "$ESP_PARTUUID" "$ESP_SIZE" "EFI")"
boot_dev="$(check_partition BOOT "$BOOT_PARTUUID" "$BOOT_SIZE" "Linux Filesystem")"
root_dev="$(check_partition ROOT "$ROOT_PARTUUID" "$ROOT_SIZE" "Linux Filesystem")"

# All three must sit on the same physical disk.
parent() { plist_get ParentWholeDisk "$1"; }
[[ "$(parent "$esp_dev")" == "$(parent "$boot_dev")" && "$(parent "$boot_dev")" == "$(parent "$root_dev")" ]] ||
  die "the Aurora partitions are not all on the same disk"

# Every build below links its result in $ROOTS_DIR, which makes it a GC root.
# Otherwise Nix deletes the VM's tools whenever the VM isn't running. A mode's
# links stay until its next run replaces them; delete the directory to let go
# of them all.
ROOTS_DIR="$STATE_DIR/gcroots"
mkdir -p "$STATE_DIR" "$ROOTS_DIR"
esp_copy="$STATE_DIR/esp.img"
if [[ $esp_rw -eq 1 ]]; then
  esp_file="$esp_dev"
else
  esp_file="$esp_copy"
fi

echo "ESP:  $esp_dev ($([[ $esp_rw -eq 1 ]] && echo "read-write" || echo "copied to $esp_copy; real ESP untouched"))"
if [[ $esp_rw -eq 0 ]]; then
  echo "note: don't run nixos-rebuild switch or boot in this VM; its ESP changes are lost. Use --esp-rw for that." >&2
fi
echo "BOOT: $boot_dev (read-write)"
echo "ROOT: $root_dev (read-write)"

build() { # build <attr> -> store path
  nix build --out-link "$ROOTS_DIR/$1" --print-out-paths --inputs-from "$REPO_DIR" "nixpkgs-unstable#$1"
}

[[ $((ramfb + gl + metal + venus + zink)) -le 1 ]] || die "--ramfb, --gl, --metal, --venus and --zink are exclusive"
# --zink is --venus with another Vulkan driver.
kosmickrisp=kosmickrisp
[[ $zink -eq 1 ]] && venus=1 kosmickrisp=kosmickrispZink
# --venus is --metal with a Vulkan device.
[[ $venus -eq 1 ]] && metal=1

# QEMU and its edk2 firmware. --gl needs vm-gl.nix's QEMU (SDL, OpenGL and
# virglrenderer on macOS) and ANGLE, which provides its EGL and GLES. --metal
# needs vm-metal.nix's QEMU, which finds ANGLE by itself.
vm_build() { # vm_build <file> <attr> -> store path
  nix build --impure --out-link "$ROOTS_DIR/${1%.nix}-${2%.out}" --print-out-paths --expr "
    (import $REPO_DIR/hosts/manzanix/$1 {
      pkgs = (builtins.getFlake \"git+file://$REPO_DIR\").inputs.nixpkgs-unstable.legacyPackages.aarch64-darwin;
    }).$2"
}
if [[ $gl -eq 1 ]]; then
  echo "building GL-enabled qemu and ANGLE (vm-gl.nix)..."
  angle="$(vm_build vm-gl.nix angle.out)"
  if [[ -z "${QEMU:-}" ]]; then
    QEMU="$(vm_build vm-gl.nix qemu.out)/bin/qemu-system-aarch64"
  fi
elif [[ $metal -eq 1 && -z "${QEMU:-}" ]]; then
  echo "building qemu for the Cocoa GL window (vm-metal.nix)..."
  QEMU="$(vm_build vm-metal.nix qemu.out)/bin/qemu-system-aarch64"
elif [[ -z "${QEMU:-}" ]]; then
  echo "building qemu from $REPO_DIR's nixpkgs-unstable..."
  QEMU="$(build qemu)/bin/qemu-system-aarch64"
fi
[[ -x "$QEMU" ]] || die "not executable: $QEMU"
if [[ $venus -eq 1 ]]; then
  vk_icd="$(vm_build vm-metal.nix "$kosmickrisp.out")/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json"
  [[ -f "$vk_icd" ]] || die "no Vulkan driver manifest: $vk_icd"
fi
fw_dir="$(cd "$(dirname "$QEMU")/../share/qemu" && pwd)"
fw_code="$fw_dir/edk2-aarch64-code.fd"
fw_vars_template="$fw_dir/edk2-arm-vars.fd"
[[ -f "$fw_code" && -f "$fw_vars_template" ]] || die "edk2 firmware not found in $fw_dir"

# nbdkit, patched twice:
# - nbdkit-darwin-device-block-size.patch: nbdkit sizes macOS block devices
#   as DKIOCGETBLOCKCOUNT * 512, but this Mac's NVMe has 4096-byte blocks, so
#   unpatched it sees every partition at 1/8 of its size.
# - nbdkit-partitioning-guid.patch: adds guid=, so the virtual partitions can
#   carry the real PARTUUIDs instead of random ones.
if [[ -z "${NBDKIT:-}" ]]; then
  echo "building patched nbdkit from $REPO_DIR's nixpkgs-unstable..."
  NBDKIT="$(nix build --impure --out-link "$ROOTS_DIR/nbdkit" --print-out-paths --expr "
    let pkgs = (builtins.getFlake \"git+file://$REPO_DIR\").inputs.nixpkgs-unstable.legacyPackages.aarch64-darwin;
    in pkgs.nbdkit.overrideAttrs (o: {
      patches = (o.patches or [ ]) ++ [
        $REPO_DIR/hosts/manzanix/nbdkit-darwin-device-block-size.patch
        $REPO_DIR/hosts/manzanix/nbdkit-partitioning-guid.patch
      ];
      doCheck = false;
    })")/bin/nbdkit"
fi
[[ -x "$NBDKIT" ]] || die "not executable: $NBDKIT"

# fdtput, to add the ESP handoff to the device tree.
fdtput="$(build dtc)/bin/fdtput"

fw_vars="$STATE_DIR/efivars.fd"
dtb="$STATE_DIR/virt.dtb"
pads=("$STATE_DIR/pad1.img" "$STATE_DIR/pad2.img" "$STATE_DIR/pad3.img")

# Everything that shapes the generated device tree; the dump and the real
# run must agree on it.
machine_args=(
  -machine virt,acpi=off
  -accel hvf
  -cpu host
  -smp "$CPUS"
  -m "$MEM"
)

# virtio-gpu needs virtio_gpu in the initrd (configuration.nix): the
# firmware's framebuffer stops being shown once Linux starts, and simpledrm
# keeps drawing on it. ramfb's framebuffer survives into Linux, so simpledrm
# works there with no module.
if [[ $ramfb -eq 1 ]]; then
  display=(-device ramfb -display cocoa)
elif [[ $gl -eq 1 ]]; then
  display=(-device virtio-gpu-gl-pci -display sdl,gl=es)
elif [[ $venus -eq 1 ]]; then
  # hostmem is guest address space for mapping Vulkan memory, not RAM.
  display=(-device virtio-gpu-gl-pci,venus=on,blob=on,hostmem=4G -display cocoa,gl=es)
elif [[ $metal -eq 1 ]]; then
  display=(-device virtio-gpu-gl-pci -display cocoa,gl=es)
else
  display=(-device virtio-gpu-pci -display cocoa)
fi

qemu_args=(
  -name manzanix
  "${machine_args[@]}"
  -dtb "$dtb"

  -drive "if=pflash,format=raw,unit=0,readonly=on,file=$fw_code"
  -drive "if=pflash,format=raw,unit=1,file=$fw_vars"

  "${display[@]}"
  -device qemu-xhci
  -device usb-kbd
  -device usb-tablet
  -nic user,model=virtio-net-pci
  -device virtio-rng-pci
  -serial mon:stdio
)

# nbdkit runs QEMU itself (--run) and exits when QEMU does. $unixsocket is
# expanded by the shell nbdkit starts, so it stays unexpanded here.
run_cmd=""
if [[ $gl -eq 1 ]]; then
  # sudo clears the environment, so set these inside the command. SDL loads
  # ANGLE for its GLES context; ANGLE renders with Metal.
  run_cmd="$(printf '%q ' env \
    "SDL_EGL_LIBRARY=$angle/lib/libEGL.dylib" \
    "SDL_OPENGL_LIBRARY=$angle/lib/libGLESv2.dylib" \
    ANGLE_DEFAULT_PLATFORM=metal)"
elif [[ $metal -eq 1 ]]; then
  run_env=(ANGLE_DEFAULT_PLATFORM=metal)
  [[ $venus -eq 1 ]] && run_env+=("VK_DRIVER_FILES=$vk_icd")
  [[ $zink -eq 1 ]] && run_env+=(MESA_KK_EXPERIMENTAL=all)
  run_cmd="$(printf '%q ' env "${run_env[@]}")"
fi
run_cmd+="$(printf '%q ' "$QEMU" "${qemu_args[@]}")"
run_cmd+='-drive "if=none,id=disk,format=raw,file.driver=nbd,file.server.type=unix,file.server.path=$unixsocket"'
run_cmd+=' -device virtio-blk-pci,drive=disk,bootindex=0'

nbdkit_cmd=(
  "$NBDKIT" -U - --run "$run_cmd"
  partitioning partition-type=gpt
  type-guid="$TYPE_RESERVED" file="${pads[0]}" file="${pads[1]}" file="${pads[2]}"
  type-guid="$TYPE_ESP" guid="$ESP_PARTUUID" file="$esp_file"
  type-guid=default guid="$BOOT_PARTUUID" file="$boot_dev"
  guid="$ROOT_PARTUUID" file="$root_dev"
)

if [[ $dry_run -eq 1 ]]; then
  echo
  echo "dry run; would run:"
  printf 'sudo'
  printf ' %q' "${nbdkit_cmd[@]}"
  echo
  exit 0
fi

# Writable UEFI variable store, kept between runs. The VM wants raw,
# whatever format the template is in.
if [[ ! -f "$fw_vars" ]]; then
  "$(dirname "$QEMU")/qemu-img" convert -O raw "$fw_vars_template" "$fw_vars.tmp"
  mv "$fw_vars.tmp" "$fw_vars"
fi
chmod u+w "$fw_vars"

# QEMU's device tree plus the ESP handoff m1n1 gives natively (lowercase,
# as Aurora's initrd expects).
rm -f "$dtb"
"$QEMU" "${machine_args[@]}" -machine dumpdtb="$dtb" -display none >/dev/null
"$fdtput" -t s "$dtb" /chosen asahi,efi-system-partition "$(tr 'A-Z' 'a-z' <<<"$ESP_PARTUUID")"

# Placeholder partitions 1-3.
for pad in "${pads[@]}"; do
  [[ -f "$pad" ]] || /bin/dd if=/dev/zero of="$pad" bs=1048576 count=1 status=none
done

# Only one VM at a time: two writers would corrupt the filesystems.
lock_dir="$STATE_DIR/lock"
if ! mkdir "$lock_dir" 2>/dev/null; then
  pid="$(cat "$lock_dir/pid" 2>/dev/null || true)"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    die "another VM is running (pid $pid)"
  fi
  die "stale lock at $lock_dir (pid ${pid:-unknown} is gone); remove it if no VM is running"
fi
echo $$ >"$lock_dir/pid"
trap 'rm -rf "$lock_dir"' EXIT

sudo -v

# Refuse if anything on the host already has a partition open.
for dev in "$esp_dev" "$boot_dev" "$root_dev"; do
  if holders="$(sudo lsof -- "$dev" 2>/dev/null)" && [[ -n "$holders" ]]; then
    echo "$holders" >&2
    die "$dev is open by another process"
  fi
done

if [[ $esp_rw -eq 0 ]]; then
  echo "copying the ESP to $esp_copy..."
  rm -f "$esp_copy"
  sudo /bin/dd if="$esp_dev" of="$esp_copy" bs=1048576 status=none
  sudo chown "$(id -u):$(id -g)" "$esp_copy"
  [[ "$(/usr/bin/stat -f %z "$esp_copy")" == "$ESP_SIZE" ]] || die "ESP copy has the wrong size"
fi

# nbdkit and QEMU run as root only because the raw partitions are root-owned.
sudo "${nbdkit_cmd[@]}"
