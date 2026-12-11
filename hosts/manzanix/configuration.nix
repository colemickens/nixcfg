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
    ../../profiles/addon-devtools.nix
    ../../profiles/user-cole.nix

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

    nixcfg.desktop.biri-gpui-shell.enable = lib.mkDefault true;
    specialisation = {
      cosmic.configuration = {
        nixcfg.desktop.biri-gpui-shell.enable = false;
        nixcfg.desktop.cosmic.enable = true;
      };
      tidewm.configuration = {
        nixcfg.desktop.biri-gpui-shell.enable = false;
        nixcfg.desktop.tidewm-gpui-shell.enable = true;
      };
      # denial.configuration = {
      #   nixcfg.desktop.biri-gpui-shell.enable = false;
      #   nixcfg.desktop.denial.enable = true;
      # };
    };

    boot.loader.grub.timeoutStyle = "menu";
    boot.loader.grub.timeout = 5;

    aurora.desktop = "minimal";
    system.stateVersion = "26.05";
    aurora.imageLayout = lib.mkForce {
      rootUUID = "3e38403c-c023-5cd8-ad8a-2b5201ea9a1e";
      bootUUID = "8fa8c04c-7c24-55db-bbf5-5b077e43a6a5";
      efiUUID = "1F0F-7CA6";
    };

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
