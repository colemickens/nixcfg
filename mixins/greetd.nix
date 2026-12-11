{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.nixcfg.desktop.greetd;
in
{
  options = {
    nixcfg.desktop.greetd = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to enable greetd with tuigreet for Wayland sessions.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.greetd = {
      enable = true;
      settings = {
        default_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --time --sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";
          user = "greeter";
        };
      };
    };
  };
}
