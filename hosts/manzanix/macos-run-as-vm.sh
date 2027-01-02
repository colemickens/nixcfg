#!/usr/bin/env bash
# Boot the Aurora (NixOS) install on this Mac's Linux partitions in a QEMU VM
# under macOS, using Hypervisor.framework.
#
# The guest sees one virtual GPT disk, made of the Aurora partitions alone: a
# flat VMDK, which is a text file that tells QEMU which files and devices to
# join. It never sees disk0 itself, so the macOS partitions cannot be reached
# from inside the VM. The virtual GPT is built fresh on every run and never
# written to the real disk:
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
# away, unless --esp-rw is given; then the real ESP is used.
#
# The partitions are found by their GPT partition UUIDs, not by diskNsM
# numbers, which can change. Before starting, the script checks that each one
# is on an internal disk, has the expected type and size, is not mounted by
# macOS, and is not held open by any process; any mismatch aborts.
#
# The external games drive (games-drive.nix) is attached too if it is plugged in
# when the VM starts. The guest gets only its partition named "manzanix-games",
# read-write, as a second disk.
#
# Usage: macos-run-as-vm.sh [--dry-run] [--esp-rw] [--graphics=MODE] [--session=NAME]
#   --dry-run   run every check, print the command, and exit without
#               starting QEMU
#   --esp-rw    give the guest the real ESP instead of a copy (needed for
#               `nixos-rebuild switch` or `boot` in the guest, which
#               reinstalls GRUB and stages this Mac's Stage 2)
#   --graphics=zink|software|ramfb
#               how the guest draws, see below; the default is zink
#   --session=NAME
#               the desktop session that GRUB boots by default, such as nourish.
#               The installed system must have it in vm.nix, or GRUB picks
#               its first entry. zink only; without it, GRUB picks "vm"
#
# Graphics modes, all in QEMU's own window:
#   zink        virtio-gpu with the Mac's GPU behind it: Vulkan and OpenGL 4.6.
#               For a usable desktop. Mesa's venus driver in the guest,
#               KosmicKrisp (Vulkan on Metal) on this Mac, and Zink (OpenGL on
#               Vulkan) on top. QEMU is built from vm-qemu.nix, KosmicKrisp from
#               vm-mesa-host.nix. GRUB boots the "vm" specialisation by default,
#               which works only in this mode.
#               The trackpad's gestures go to the guest too. For swipes of three
#               or more fingers, the terminal must be allowed to control the whole
#               Mac in System Settings > Privacy & Security > System & App
#               Protection Override, or macOS also acts on them.
#               Cmd+Tab and other macOS shortcuts go to the guest as well, while
#               the pointer is in the window. That needs the same permission.
#               Ctrl+Option+G gives the keyboard and the mouse back to macOS
#               until you click in the window or return to it. Ctrl+Option+F
#               enters or leaves fullscreen, which also covers the area beside
#               the notch. There, hold the pointer against the top edge for a
#               moment to get the menu bar and the title bar.
#               Copied text is shared both ways. The guest gets what is copied on
#               the Mac at once, not only when it is pasted there.
#               Sound plays on the Mac's default output. There is no microphone.
#   software    virtio-gpu without acceleration: the guest draws everything on
#               the CPU. Uses nixpkgs' plain QEMU. For getting at the install
#               when zink does not work.
#   ramfb       the same, but with a ramfb display instead of virtio-gpu: the
#               guest only draws into the framebuffer the firmware set up. For
#               generations whose initrd lacks virtio_gpu (the screen goes dark
#               at boot and hides the LUKS prompt).
#
# Environment: AURORA_VM_MEM (default 16G), AURORA_VM_CPUS (default 8),
#              AURORA_VM_BALLOON=0 (zink only: stop the guest from giving free
#              memory back to macOS),
#              QEMU (path to a qemu-system-aarch64; the default is built from
#              this flake's nixpkgs-unstable)

set -euo pipefail
set -x

# GPT partition UUIDs of the Aurora partitions (diskutil info: "Disk / Partition UUID").
ESP_PARTUUID="EE46821A-0828-4732-9449-9F6E28C45F15"
BOOT_PARTUUID="B92FD8FF-113F-4732-8CEC-24B555C57BFD"
ROOT_PARTUUID="95EEF5DC-7F70-440D-B2EB-3C0ED7723B49"

# Expected sizes in bytes, as a second guard against picking the wrong partition.
ESP_SIZE=536870912
BOOT_SIZE=1073741824
ROOT_SIZE=286998085632

# GPT name of the games drive's partition. Its UUID and size are not checked, so
# that any drive formatted as README.md says works.
GAMES_PARTNAME="manzanix-games"

# Partition type GUIDs for the virtual GPT.
TYPE_RESERVED="8DA63339-0007-60C0-C436-083AC8230908" # Linux reserved
TYPE_ESP="C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
TYPE_LINUX="0FC63DAF-8483-4772-8E79-3D69D8477DE4"

MEM="${AURORA_VM_MEM:-16G}"
CPUS="${AURORA_VM_CPUS:-8}"
BALLOON="${AURORA_VM_BALLOON:-1}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/manzanix-vm"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

dry_run=0
esp_rw=0
graphics=zink
session=
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=1 ;;
    --esp-rw) esp_rw=1 ;;
    --graphics=zink | --graphics=software | --graphics=ramfb) graphics="${arg#*=}" ;;
    --graphics | --graphics=*)
      echo "use --graphics=zink, --graphics=software or --graphics=ramfb" >&2
      exit 2
      ;;
    --session=*)
      session="${arg#*=}"
      if [[ ! "$session" =~ ^[a-z0-9-]+$ ]]; then
        echo "use --session=NAME, such as --session=nourish" >&2
        exit 2
      fi
      ;;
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

[[ -z "$session" || $graphics == zink ]] || die "--session needs --graphics=zink"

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

# Print the /dev node of the games drive's partition, or nothing if it is not
# plugged in.
find_games() {
  local dev found=""
  for dev in /dev/disk*s*; do
    [[ "$dev" =~ ^/dev/disk[0-9]+s[0-9]+$ ]] || continue
    [[ "$(plist_get IORegistryEntryName "$dev")" == "$GAMES_PARTNAME" ]] || continue
    [[ -z "$found" ]] || die "both $found and $dev are named $GAMES_PARTNAME"
    found="$dev"
  done
  [[ -n "$found" ]] || return 0

  [[ "$(plist_get Internal "$found")" == "false" ]] || die "games drive ($found): not on an external disk"
  [[ "$(plist_get Content "$found")" == "Linux Filesystem" ]] ||
    die "games drive ($found): partition type '$(plist_get Content "$found")' != expected 'Linux Filesystem'"
  [[ -z "$(plist_get MountPoint "$found")" ]] ||
    die "games drive ($found): mounted by macOS at $(plist_get MountPoint "$found"); unmount it first (diskutil unmount $found)"

  echo "$found"
}
games_dev="$(find_games)"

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
echo "GAMES: $([[ -n "$games_dev" ]] && echo "$games_dev (read-write)" || echo "not plugged in")"

build() { # build <attr> -> store path; ^out leaves out man pages, which some packages add
  nix build --out-link "$ROOTS_DIR/$1" --print-out-paths --inputs-from "$REPO_DIR" "nixpkgs-unstable#$1^out"
}

# QEMU and its edk2 firmware. zink needs vm-qemu.nix's QEMU, and
# KosmicKrisp from vm-mesa-host.nix.
vm_build() { # vm_build <name of a .nix file beside this script> -> store path
  nix build --impure --out-link "$ROOTS_DIR/$1" --print-out-paths --expr "
    ((builtins.getFlake \"git+file://$REPO_DIR\").inputs.nixpkgs-unstable.legacyPackages.aarch64-darwin.callPackage
      $REPO_DIR/hosts/manzanix/$1.nix { }).out"
}
if [[ $graphics == zink && -z "${QEMU:-}" ]]; then
  echo "building the patched qemu (vm-qemu.nix)..."
  QEMU="$(vm_build vm-qemu)/bin/qemu-system-aarch64"
elif [[ -z "${QEMU:-}" ]]; then
  echo "building qemu from $REPO_DIR's nixpkgs-unstable..."
  QEMU="$(build qemu)/bin/qemu-system-aarch64"
fi
[[ -x "$QEMU" ]] || die "not executable: $QEMU"
if [[ $graphics == zink ]]; then
  vk_icd="$(vm_build vm-mesa-host)/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json"
  [[ -f "$vk_icd" ]] || die "no Vulkan driver manifest: $vk_icd"
fi
fw_dir="$(cd "$(dirname "$QEMU")/../share/qemu" && pwd)"
fw_code="$fw_dir/edk2-aarch64-code.fd"
fw_vars_template="$fw_dir/edk2-arm-vars.fd"
[[ -f "$fw_code" && -f "$fw_vars_template" ]] || die "edk2 firmware not found in $fw_dir"

# fdtput, to add the ESP handoff to the device tree.
fdtput="$(build dtc)/bin/fdtput"
# sgdisk, to make the virtual GPT.
sgdisk="$(build gptfdisk)/bin/sgdisk"

fw_vars="$STATE_DIR/efivars.fd"
dtb="$STATE_DIR/virt.dtb"

# The virtual disk, in 512-byte sectors: 4 MiB with the GPT and placeholders
# 1-3, the three partitions, then 1 MiB that ends in the backup GPT.
disk="$STATE_DIR/disk.vmdk"
disk_head="$STATE_DIR/disk-head.img"
disk_tail="$STATE_DIR/disk-tail.img"
esp_start=8192
boot_start=$((esp_start + ESP_SIZE / 512))
root_start=$((boot_start + BOOT_SIZE / 512))
tail_start=$((root_start + ROOT_SIZE / 512))
disk_sectors=$((tail_start + 2048))

# /dev/rdiskN is /dev/diskN without macOS's buffer cache, which costs CPU time.
# The guest has its own cache.
raw() { echo "${1/#\/dev\/disk//dev/rdisk}"; }

# Keep a comment right before the first RW line: after a blank line, QEMU
# would add that extent twice and shift everything behind it.
disk_descriptor="# Disk DescriptorFile
version=1
CID=fffffffe
parentCID=ffffffff
createType=\"monolithicFlat\"
# Extents
RW $esp_start FLAT \"$disk_head\" 0
RW $((ESP_SIZE / 512)) FLAT \"$(raw "$esp_file")\" 0
RW $((BOOT_SIZE / 512)) FLAT \"$(raw "$boot_dev")\" 0
RW $((ROOT_SIZE / 512)) FLAT \"$(raw "$root_dev")\" 0
RW 2048 FLAT \"$disk_tail\" 0"

# Everything that shapes the generated device tree; the dump and the real
# run must agree on it.
machine_args=(
  -machine virt,acpi=off
  -accel hvf
  -cpu host
  -smp "$CPUS"
  -m "$MEM"
)

# virtio-gpu needs virtio_gpu in the initrd (vm.nix): the
# firmware's framebuffer stops being shown once Linux starts, and simpledrm
# keeps drawing on it. ramfb's framebuffer survives into Linux, so simpledrm
# works there with no module.
if [[ $graphics == ramfb ]]; then
  display=(-device ramfb -display cocoa)
elif [[ $graphics == zink ]]; then
  # hostmem is guest address space for mapping Vulkan memory, not RAM.
  # zoom-to-fit makes the window resizable; the guest follows its size, unless
  # its compositor has a fixed mode set. full-grab takes Cmd+Tab and the like
  # from macOS while the pointer is in the window.
  display=(-device virtio-gpu-gl-pci,venus=on,blob=on,hostmem=4G -display cocoa,gl=es,zoom-to-fit=on,full-grab=on)
  # The guest gets gestures from the Mac's trackpad as raw touches. The pointer
  # and clicks still come from usb-tablet below.
  display+=(-device virtio-touchpad-pci)
  # Clipboard sharing, for vm-clipboard in the "vm" specialisation.
  display+=(
    -device virtio-serial-pci
    -chardev qemu-vdagent,id=vdagent,name=vdagent,clipboard=on
    -device virtserialport,chardev=vdagent,name=com.redhat.spice.0
  )
  # Sound, output only. Not coreaudio: it sets the output device's own format,
  # which can put Bluetooth headsets into call mode, and it plays at the wrong
  # speed if the device doesn't take that format.
  display+=(-audiodev sdl,id=audio -device virtio-sound-pci,audiodev=audio,streams=1)
  # Needs vm-qemu-hvf-discard-ram.patch: with plain QEMU this frees nothing, and
  # macOS counts even more memory as used.
  [[ $BALLOON == 1 ]] && display+=(-device virtio-balloon-pci,free-page-reporting=on)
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
  # With the default 4 ports, QEMU puts all but one of vm-usb.nu's devices behind
  # a slow USB 1.1 hub.
  -device qemu-xhci,p2=15,p3=15
  -device usb-kbd
  -device usb-tablet
  -nic user,model=virtio-net-pci
  -device virtio-rng-pci
  # The Mac's clock, for chrony in vm.nix.
  -device virtio-rtc-pci
  -serial mon:stdio
  # For vm-usb.nu. Only root can connect, as QEMU runs as root.
  -qmp "unix:$STATE_DIR/qmp.sock,server=on,wait=off"

  # Without cache=none, QEMU doesn't align I/O to the raw devices' 4096-byte
  # blocks, and macOS rejects anything smaller, such as the firmware's reads.
  -drive "if=none,id=disk,format=vmdk,cache=none,file=$disk"
  -device virtio-blk-pci,drive=disk,bootindex=0
)

if [[ -n "$games_dev" ]]; then
  qemu_args+=(
    -drive "if=none,id=games,format=raw,file.driver=host_device,file.filename=$games_dev"
    -device virtio-blk-pci,drive=games
  )
fi

# GRUB boots the "vm" specialisation, or the one for --session, when it sees this (vm.nix).
[[ $graphics == zink ]] && qemu_args+=(-smbios "type=1,family=manzanix-zink${session:+-$session}")

# Once a minute, log how many files QEMU has open, by type, to find out what
# uses them up (AGENTS-TODO.md). This runs inside QEMU's own sudo, as a second
# one could take the terminal's input away from QEMU. $$ is QEMU's PID, because
# exec keeps it.
fd_log="$STATE_DIR/open-files.log"
# shellcheck disable=SC2016
with_fd_log='
  log=$1
  shift
  (
    while sleep 60 && kill -0 $$; do
      /usr/sbin/lsof -nP -p $$ | /usr/bin/awk -v now="$(date "+%F %T")" "
        \$4 ~ /^[0-9]/ { n[\$5]++; total++ }
        END {
          printf \"%s total=%d\", now, total
          for (t in n) printf \" %s=%d\", t, n[t]
          print \"\"
        }"
    done </dev/null >>"$log" 2>/dev/null &
  )
  exec "$@"
'

vm_cmd=(sudo /bin/bash -c "$with_fd_log" bash "$fd_log")
if [[ $graphics == zink ]]; then
  # sudo clears the environment, so set these inside the command. QEMU draws
  # its window with ANGLE, which renders with Metal.
  vm_cmd+=(
    env
    ANGLE_DEFAULT_PLATFORM=metal
    "VK_DRIVER_FILES=$vk_icd"
    MESA_KK_EXPERIMENTAL=all
  )
fi
vm_cmd+=("$QEMU" "${qemu_args[@]}")

if [[ $dry_run -eq 1 ]]; then
  echo
  echo "dry run; would write $disk:"
  echo "$disk_descriptor"
  echo
  echo "and run:"
  printf '%q ' "${vm_cmd[@]}"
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
for dev in "$esp_dev" "$boot_dev" "$root_dev" ${games_dev:+"$games_dev"}; do
  holders="$(sudo lsof -- "$dev" "$(raw "$dev")" 2>/dev/null || true)"
  if [[ -n "$holders" ]]; then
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

# Make the GPT on a sparse file as large as the whole disk, then keep only the
# parts around the partitions.
echo "$disk_descriptor" >"$disk"
gpt="$STATE_DIR/gpt.img"
rm -f "$gpt" "$disk_head" "$disk_tail"
/usr/bin/truncate -s $((disk_sectors * 512)) "$gpt"
"$sgdisk" --set-alignment=2048 \
  --new=1:2048:4095 --typecode=1:"$TYPE_RESERVED" \
  --new=2:4096:6143 --typecode=2:"$TYPE_RESERVED" \
  --new=3:6144:8191 --typecode=3:"$TYPE_RESERVED" \
  --new=4:$esp_start:$((boot_start - 1)) --typecode=4:"$TYPE_ESP" --partition-guid=4:"$ESP_PARTUUID" \
  --new=5:$boot_start:$((root_start - 1)) --typecode=5:"$TYPE_LINUX" --partition-guid=5:"$BOOT_PARTUUID" \
  --new=6:$root_start:$((tail_start - 1)) --typecode=6:"$TYPE_LINUX" --partition-guid=6:"$ROOT_PARTUUID" \
  "$gpt" >/dev/null
/bin/dd if="$gpt" of="$disk_head" bs=512 count=$esp_start status=none
/bin/dd if="$gpt" of="$disk_tail" bs=512 skip=$tail_start status=none
rm -f "$gpt"

# Written here first, so that the log belongs to the user and not to root.
echo "$(date "+%F %T") VM started" >>"$fd_log"

# QEMU runs as root only because the raw partitions are root-owned.
"${vm_cmd[@]}"
