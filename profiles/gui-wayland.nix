{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

let
  cfg = config.nixcfg.desktop.wayland;
in
{
  imports = [
    inputs.cardwire.nixosModules.default
  ];

  options = {
    nixcfg.desktop.wayland = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to enable common Wayland desktop settings and packages.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.cardwire.enable = false;

    programs = {
      wshowkeys.enable = true;
    };

    services.input-remapper.enable = true;
    programs.ydotool = {
      enable = true;
      group = "ydotool";
    };

    home-manager.users.cole =
      { pkgs, ... }:
      {
        home.sessionVariables = {
          XDG_SESSION_TYPE = "wayland";
          NIXOS_OZONE_WL = "1";
          MOZ_ENABLE_WAYLAND = "1";
        };

        home.packages = with pkgs; [
          qt5.qtwayland
          qt6.qtwayland

          gradia

          slurp # area selection
          wl-clipboard # wl-{copy,paste}
          wf-recorder # screen record
          wl-screenrec # screen record (vaapi + rust)
          wev # event viewer
          wtype # virtual keystroke insertion
          waypipe

          wl-gammarelay-rs
        ];
      };
  };
}
