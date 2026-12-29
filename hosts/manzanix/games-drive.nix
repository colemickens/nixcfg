# An external drive for Steam games, mounted at /mnt/games whenever it is
# plugged in. macos-run-as-vm.sh attaches it to the VM. README.md says how to
# format one.
{
  fileSystems."/mnt/games" = {
    device = "/dev/disk/by-label/manzanix-games";
    fsType = "ext4";
    options = [
      "noatime"
      # Boot never waits for the drive; the udev rule below mounts it instead.
      "noauto"
      "nofail"
    ];
  };

  # Not x-systemd.automount: Steam's sandbox may fail to start if it finds an
  # automount whose drive is missing.
  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEM=="block", ENV{ID_FS_LABEL}=="manzanix-games", TAG+="systemd", ENV{SYSTEMD_WANTS}+="mnt-games.mount"
  '';
}
