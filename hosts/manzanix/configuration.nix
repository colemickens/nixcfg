{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  imports = [
    inputs.aurora.inputs.apple-silicon.nixosModules.default
    inputs.aurora.nixosModules.default
    # inputs.aurora.nixosModules.image
    inputs.aurora.nixosModules.installed

    ../../profiles/gui.nix
    ../../profiles/addon-aitools.nix
    ../../profiles/addon-devtools.nix
    ../../profiles/addon-gaming.nix

    ../../mixins/syncthing.nix

    inputs.determinate.nixosModules.default

    ./unfree.nix
    ./games-drive.nix
    ./vm.nix

    inputs.bootvine.nixosModules.default
  ];

  config = {
    nixpkgs.overlays = [
      inputs.aurora.inputs.apple-silicon.overlays.default
      inputs.aurora.overlays.default
    ];

    nixcfg.common.defaultBootloaderConfig = false;
    nixcfg.common.useZfs = false;

    time.timeZone = lib.mkForce null;

    services.chrony.enable = true;

    nixcfg.desktop.session = lib.mkDefault "biri";
    specialisation = {
      # disabled: slow to build with Aurora's libinput, see AGENTS-TODO.md
      # cosmic.configuration.nixcfg.desktop.session = "cosmic";
      # tidewm.configuration.nixcfg.desktop.session = "tidewm";
      nourish.configuration.nixcfg.desktop.session = "nourish";
    };

    services.bootvine.enable = true;

    boot.loader.grub.timeoutStyle = "menu";
    boot.loader.grub.timeout = 5;

    environment.variables.NH_OS_FLAKE = "/home/cole/code/nixcfg";

    # For checking and benchmarking graphics, natively and in macos-run-as-vm.sh.
    environment.systemPackages = with pkgs; [
      glmark2
      mesa-demos # eglinfo
      vulkan-tools # vulkaninfo, vkcube
    ];

    aurora.desktop = "minimal";
    # Aurora keeps sshd from starting at boot even when it is enabled, see
    # AGENTS-TODO.md.
    aurora.openssh.startAtBoot = true;
    system.stateVersion = "26.05";
    aurora.imageLayout = lib.mkForce {
      rootUUID = "3e38403c-c023-5cd8-ad8a-2b5201ea9a1e";
      bootUUID = "8fa8c04c-7c24-55db-bbf5-5b077e43a6a5";
      efiUUID = "1F0F-7CA6";
    };

    # Which Mac this disk belongs to; Aurora requires it to pick the Stage 2.
    # On the Mac it is checked against the device tree. In macos-run-as-vm.sh
    # there is no Apple device tree, so nothing checks it there.
    aurora.stage2.board = "j704";

    boot.loader.efi.efiSysMountPoint = "/boot/efi";
    fileSystems."/" = {
      device = "/dev/disk/by-label/AURORA_ROOT";
      fsType = "btrfs";
      options = [
        "subvol=root"
        "compress=zstd:1"
      ];
    };
    fileSystems."/home" = {
      device = "/dev/disk/by-label/AURORA_ROOT";
      fsType = "btrfs";
      options = [
        "subvol=home"
        "compress=zstd:1"
      ];
    };
    fileSystems."/boot" = {
      device = "/dev/disk/by-label/AURORA_BOOT";
      fsType = "ext4";
    };
    fileSystems."/boot/efi" = {
      device = "/dev/disk/by-label/EFI\\x20-\\x20AUROR";
      fsType = "vfat";
    };

    # Without swap, running out of memory makes the kernel drop and re-read the
    # code of running programs, and everything stalls. zswap is compressed RAM in
    # front of the swap file, so cold pages can leave RAM altogether.
    # btrfs can't snapshot the root subvolume while the file is in use.
    boot.zswap.enable = true;
    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 16 * 1024; # MiB
      }
    ];

    networking.hostName = "manzanix";
    aurora.firstboot.passwordHooks = false;
  };
}
