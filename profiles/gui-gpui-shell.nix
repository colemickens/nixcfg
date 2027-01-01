{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  session = config.nixcfg.desktop.session;
in
{
  config = lib.mkIf (session == "biri" || session == "tidewm") {
    nixcfg.desktop.wayland.enable = lib.mkDefault true;
    nixcfg.desktop.greetd.enable = lib.mkDefault true;

    environment.systemPackages = [
      inputs.gpui-shell.packages.${pkgs.stdenv.hostPlatform.system}.default
      pkgs.xwayland-satellite
    ];

    home-manager.users.cole = {
      home.pointerCursor = {
        enable = true;
        name = "macOS-White";
        package = pkgs.apple-cursor;
        size = 24;
        gtk.enable = true;
        x11.enable = true;
      };

      services.wpaperd = {
        enable = true;
        #settings.default.path = pkgs.fetchurl {
        #  name = "wallpaper.jpg";
        #  url = "https://github.com/dharmx/walls/blob/main/abstract/a_colorful_swirls_of_paint.jpg?raw=true";
        #  hash = "sha256-jOA4DZX3bEV+7Bmi+uAnVvOLxaSrbqPeJMyzcSSiVNo=";
        #};
        settings.default.path = "/home/cole/.local/share/SyncThingData/Sync/detsys-wallpaper/3440x1440/DeterminateColorway-Blur-3440x1440.png";
      };

      xdg.configFile."gpuishell/config.toml".text = ''
        [bar]
        size = 36.0
        position = "top"
        start = ["Workspaces", "SysInfo", "ActiveWindow"]
        center = []
        end = ["Systray", "Mpris", "Notifications", "KeyboardLayout", "ColorScheme", "Clock", "Settings"]
        style = "attached"

        [theme]
        default_dark = "${pkgs.base16-schemes}/share/themes/catppuccin-macchiato.yaml"
        default_light = "${pkgs.base16-schemes}/share/themes/catppuccin-latte.yaml"

        [launcher]
        width = 600.0
        height = 450.0
        margin_top = 100.0
        margin_right = 0.0
        margin_bottom = 0.0
        margin_left = 0.0

        [osd]
        position = "right"

        [control_center.power_actions]
        sleep = "systemctl suspend"
        reboot = "systemctl reboot"
        poweroff = "systemctl poweroff"
      '';
    };
  };
}
