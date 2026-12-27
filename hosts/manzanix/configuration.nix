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

    inputs.determinate.nixosModules.default

    ./unfree.nix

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

    nixcfg.desktop.session = lib.mkDefault "biri";
    specialisation = {
      cosmic.configuration.nixcfg.desktop.session = "cosmic";
      tidewm.configuration.nixcfg.desktop.session = "tidewm";
      # For macos-run-as-vm.sh --zink only: OpenGL as Zink on the Mac's Vulkan.
      vm.configuration = {
        hardware.graphics.package = lib.mkForce (
          import ./vm-zink.nix {
            pkgs = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
          }
        );
        # Aurora's are for the real GPU, and its lavapipe collides with Mesa's.
        hardware.graphics.extraPackages = lib.mkForce [ ];
        environment.sessionVariables.MESA_LOADER_DRIVER_OVERRIDE = "zink";
      };
    };

    boot.loader.grub.timeoutStyle = "menu";
    boot.loader.grub.timeout = 5;
    # macos-run-as-vm.sh: show the LUKS prompt on a virtio-gpu display.
    boot.initrd.availableKernelModules = [ "virtio_gpu" ];

    aurora.desktop = "minimal";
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

    networking.hostName = "manzanix";
    aurora.firstboot.passwordHooks = false;
  };
}
