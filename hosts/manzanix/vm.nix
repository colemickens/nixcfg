# What manzanix needs to run in macos-run-as-vm.sh. Specialisations can't contain
# others, so each desktop session for the VM is its own entry here.
{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

let
  # Menu title -> desktop session.
  vmSessions = {
    vm = "biri";
    vm-nourish = "nourish";
  };

  # For macos-run-as-vm.sh --graphics=zink only: OpenGL as Zink on the Mac's Vulkan.
  mkVm = name: session: {
    configuration = {
      nixcfg.desktop.session = session;

      hardware.graphics.package = lib.mkForce (
        inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.callPackage
          ./vm-mesa-guest.nix
          { }
      );
      # Aurora's are for the real GPU, and its lavapipe collides with Mesa's.
      hardware.graphics.extraPackages = lib.mkForce [ ];
      environment.sessionVariables.MESA_LOADER_DRIVER_OVERRIDE = "zink";
      # The VM's clock stops while the Mac sleeps, and nothing in the VM notices.
      # Follow the Mac's clock, which the script passes in as /dev/ptp0, and
      # step to it no matter how late it is.
      boot.extraModulePackages = [ config.boot.kernelPackages.virtio-rtc ];
      services.chrony = {
        servers = [ ];
        # Few and recent samples: with more, chrony takes the gap for drift, and
        # overshoots for half a minute.
        extraConfig = "refclock PHC /dev/ptp0 poll 0 dpoll -2 maxsamples 4";
        makestep.limit = -1;
        enableRTCTrimming = false; # the VM has no RTC
      };
      systemd.services.chronyd = {
        wants = [ "dev-ptp0.device" ];
        after = [ "dev-ptp0.device" ];
      };
      # A fixed menu title, for extraConfig below.
      boot.loader.grub.configurationName = name;
      # Share the clipboard with the Mac, over a port that the script adds.
      services.udev.extraRules = ''
        SUBSYSTEM=="virtio-ports", ATTR{name}=="com.redhat.spice.0", OWNER="cole"
      '';
      systemd.user.services.vm-clipboard = {
        description = "Share the clipboard with the Mac";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        unitConfig.ConditionPathExists = "/dev/virtio-ports/com.redhat.spice.0";
        serviceConfig = {
          ExecStart = lib.getExe (pkgs.callPackage ./vm-clipboard-agent.nix { });
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
    };
  };
in
{
  specialisation = lib.mapAttrs mkVm vmSessions;

  # In macos-run-as-vm.sh --graphics=zink, boot "vm" by default, or the entry for its
  # --session. The script sets the SMBIOS family (type 1, offset 26) to
  # "manzanix-zink" or "manzanix-zink-<session>". Without a matching entry GRUB boots
  # the first one.
  # Asking for a string that is not set prints an error, so read its number,
  # which is then 0, first.
  boot.loader.grub.extraConfig = ''
    insmod smbios
    set vm_family=0
    smbios --type 1 --get-byte 26 --set=vm_family
    if [ "$vm_family" != 0 ]; then
      smbios --type 1 --get-string 26 --set=vm_family
    fi
    if [ -z "$boot_once" ]; then
      if [ "$vm_family" = "manzanix-zink" ]; then
        set default="${config.system.nixos.distroName} - vm"
      fi
      ${lib.concatStrings (
        lib.mapAttrsToList (name: session: ''
          if [ "$vm_family" = "manzanix-zink-${session}" ]; then
            set default="${config.system.nixos.distroName} - ${name}"
          fi
        '') vmSessions
      )}
    fi
  '';
  # macos-run-as-vm.sh: show the LUKS prompt on a virtio-gpu display.
  boot.initrd.availableKernelModules = [ "virtio_gpu" ];
}
