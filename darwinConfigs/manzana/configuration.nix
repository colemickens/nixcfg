{
  inputs,
  pkgs,
  config,
  ...
}:
{
  imports = [
    inputs.home-manager.darwinModules.home-manager
    inputs.determinate.darwinModules.default

    inputs.sops-nix.darwinModules.sops

    ../../mixins/host-color.nix
    ../../mixins/security.nix

    ../../mixins/bat.nix
    ../../mixins/carapace.nix
    ../../mixins/cargo.nix
    ../../mixins/ghostty.nix
    ../../mixins/git.nix
    ../../mixins/jujutsu.nix
    ../../mixins/mitos.nix
    ../../mixins/nushell.nix
    ../../mixins/rio.nix
    # ../../mixins/ssh.nix
    ../../mixins/zellij.nix

    ../../profiles/addon-devtools.nix
  ];

  config = {
    nixcfg.common.hostColor = "magenta";

    home-manager.users.cole = import ../../homeManagerConfigs/cole;
    users.users.cole.home = "/Users/cole";
    home-manager.useGlobalPkgs = true;
    home-manager.useUserPackages = true;

    sops.secrets = {
      "nix-access-tokens" = {
        owner = "cole";
        sopsFile = ../../secrets/encrypted/nix-access-tokens;
        format = "binary";
      };
    };

    environment.etc."nix/nix.custom.conf".text = ''
      access-tokens = "!include ${config.sops.secrets.nix-access-tokens.path}"
    '';

    determinateNix = {
      enable = true;
      customSettings = {
        trusted-users = [
          "cole"
          "@admin"
        ];
        # /nix is a case-sensitive APFS volume, so the macOS default
        # (rename case-colliding files to `name~nix~case~hack~N`) only
        # corrupts Linux paths: the builder VM and 9p-shared guests see the
        # renamed files as-is.
        use-case-hack = false;
      };
      determinateNixd = {
        builder = {
          state = "enabled";
          memoryBytes = (8589934592 * 2);
          cpuCount = 2;
        };
      };
    };

    system.stateVersion = 6;

    programs.zsh.enable = true;

    environment.variables = {
      EDITOR = "ms";
      NH_FLAKE = "/Users/cole/code/nixcfg";
    };

    environment.systemPath = [ "$HOME/.local/bin" ];

    environment.systemPackages = with pkgs; [
      tmux
      gnused
      hexyl
      zstd
      bottom
      unar
      eza
      dua
      tio
      usbutils

      android-tools
      scrcpy
      yt-dlp

      inputs.nh.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];

    environment.variables = {
      TERMINFO_DIRS = [ ];
    };
    programs.nix-index.enable = false;

    # Fonts
    fonts.packages = with pkgs; [
      iosevka-bin
      fira-sans
    ];

    # Add ability to used TouchID for sudo authentication
    security.pam.services.sudo_local.touchIdAuth = true;
  };
}
