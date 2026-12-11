{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  cfg = config.nixcfg.desktop.tidewm-gpui-shell;
  gpuiShellPkg = inputs.gpui-shell.packages.${pkgs.stdenv.hostPlatform.system}.default;
  tidewmPkg =
    (pkgs.callPackage "${inputs.tidewm}/packaging/nix/package.nix" {
      gitCommit = inputs.tidewm.shortRev or null;
    }).overrideAttrs
      {
        # Upstream packaging/nix/package.nix omits `protocols/` from its fileset,
        # which breaks wayland_scanner on `protocols/hyprland-toplevel-export-v1.xml`.
        src = inputs.tidewm;
      };
in
{
  imports = [
    inputs.tidewm.nixosModules.default
  ];

  options = {
    nixcfg.desktop.tidewm-gpui-shell = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to enable the TideWM + gpui-shell desktop profile.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    nixcfg.desktop.wayland.enable = lib.mkDefault true;
    nixcfg.desktop.greetd.enable = lib.mkDefault true;

    programs.tidewm = {
      enable = true;
      package = tidewmPkg;
    };

    environment.systemPackages = with pkgs; [
      gpuiShellPkg
      xwayland-satellite
    ];

    home-manager.users.cole =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [
          grim
          wpaperd
        ];

        services.wpaperd = {
          enable = true;
          settings = {
            default = {
              path = pkgs.fetchurl {
                name = "wallpaper.jpg";
                url = "https://github.com/dharmx/walls/blob/main/abstract/a_colorful_swirls_of_paint.jpg?raw=true";
                hash = "sha256-jOA4DZX3bEV+7Bmi+uAnVvOLxaSrbqPeJMyzcSSiVNo=";
              };
            };
          };
        };

        xdg.configFile."gpuishell/config.toml".text = ''
          [bar]
          size = 36.0
          position = "top"
          start = ["Workspaces", "SysInfo", "ActiveWindow"]
          center = []
          end = ["Systray", "Mpris", "Notifications", "KeyboardLayout", "Clock", "Settings"]
          style = "attached"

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

        xdg.configFile."tidewm/config.wave".text = ''
          @mod = SUPER
          drag_modifier = mod

          terminal = ghostty
          welcome_hint = false
          builtin_wallpaper = false

          engine = scroll
          gaps = 12

          scroll {
              tile_proportion = 0.5
              center_focused = never
              preset_widths = [0.33333, 0.5, 0.66667]
          }

          output "Thermotrex Corporation TL140ADXP01 Unknown" {
              scale = 1.4
          }

          input {
              focus_follows_mouse = true
              numlock = true

              touchpad {
                  tap_to_click = true
                  natural_scroll = true
                  click_method = clickfinger
                  disable_while_typing = true
                  middle_emulation = true
              }
          }

          border {
              width = 4
              placement = outside
              active_from = #7fc8ffff
              active_to = #7fc8ffff
              inactive_from = #505050ff
              inactive_to = #505050ff
          }

          rounding {
              enabled = true
              radius = 12
              clip = true
          }

          shadow {
              enabled = true
              softness = 30
              spread = 5
              offset_x = 0
              offset_y = 5
              color = #00000077
          }

          spawn = ["gpuishell", "wpaperd"]

          # Apps
          bind $mod+T { spawn-terminal }
          bind $mod+Return { spawn-terminal }
          bind $mod+D { spawn:gpuishell }
          bind $mod+Space { spawn:gpuishell }
          bind $mod+Alt+L { spawn:swaylock }

          # Media and hardware keys
          bind XF86AudioRaiseVolume { "spawn:wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0" }
          bind XF86AudioLowerVolume { "spawn:wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-" }
          bind XF86AudioMute { "spawn:wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" }
          bind XF86AudioMicMute { "spawn:wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle" }

          bind XF86AudioPlay { "spawn:playerctl play-pause" }
          bind XF86AudioPause { "spawn:playerctl play-pause" }
          bind XF86AudioStop { "spawn:playerctl stop" }
          bind XF86AudioPrev { "spawn:playerctl previous" }
          bind XF86AudioNext { "spawn:playerctl next" }

          bind XF86MonBrightnessUp { "spawn:brightnessctl --class=backlight set +10%" }
          bind XF86MonBrightnessDown { "spawn:brightnessctl --class=backlight set 10%-" }

          bind XF86TouchpadToggle { toggle-touchpad }

          # Overview and close
          bind $mod+O { toggle-overview }
          bind $mod+Q { close-window }
          bind Alt+F4 { close-window }

          # Focus
          bind $mod+Left { focus-left }
          bind $mod+Down { focus-down }
          bind $mod+Up { focus-up }
          bind $mod+Right { focus-right }
          bind $mod+H { focus-left }
          bind $mod+J { focus-down }
          bind $mod+K { focus-up }
          bind $mod+L { focus-right }

          # Move / swap
          bind $mod+Ctrl+Left { swap-left }
          bind $mod+Ctrl+Down { swap-down }
          bind $mod+Ctrl+Up { swap-up }
          bind $mod+Ctrl+Right { swap-right }
          bind $mod+Ctrl+H { swap-left }
          bind $mod+Ctrl+J { swap-down }
          bind $mod+Ctrl+K { swap-up }
          bind $mod+Ctrl+L { swap-right }

          bind $mod+Home { focus-column-first }
          bind $mod+End { focus-column-last }
          bind $mod+Ctrl+Home { move-column-first }
          bind $mod+Ctrl+End { move-column-last }

          # Monitors
          bind $mod+Shift+Left { focus-monitor-left }
          bind $mod+Shift+Down { focus-monitor-down }
          bind $mod+Shift+Up { focus-monitor-up }
          bind $mod+Shift+Right { focus-monitor-right }
          bind $mod+Shift+H { focus-monitor-left }
          bind $mod+Shift+J { focus-monitor-down }
          bind $mod+Shift+K { focus-monitor-up }
          bind $mod+Shift+L { focus-monitor-right }

          bind $mod+Shift+Ctrl+Left { move-column-to-monitor-left }
          bind $mod+Shift+Ctrl+Down { move-column-to-monitor-down }
          bind $mod+Shift+Ctrl+Up { move-column-to-monitor-up }
          bind $mod+Shift+Ctrl+Right { move-column-to-monitor-right }
          bind $mod+Shift+Ctrl+H { move-column-to-monitor-left }
          bind $mod+Shift+Ctrl+J { move-column-to-monitor-down }
          bind $mod+Shift+Ctrl+K { move-column-to-monitor-up }
          bind $mod+Shift+Ctrl+L { move-column-to-monitor-right }

          # Workspaces
          bind $mod+Page_Down { workspace-down }
          bind $mod+Page_Up { workspace-up }
          bind $mod+U { workspace-down }
          bind $mod+I { workspace-up }

          bind $mod+1 { workspace:1 }
          bind $mod+2 { workspace:2 }
          bind $mod+3 { workspace:3 }
          bind $mod+4 { workspace:4 }
          bind $mod+5 { workspace:5 }
          bind $mod+6 { workspace:6 }
          bind $mod+7 { workspace:7 }
          bind $mod+8 { workspace:8 }
          bind $mod+9 { workspace:9 }

          bind $mod+Ctrl+1 { move-column-to-workspace:1 }
          bind $mod+Ctrl+2 { move-column-to-workspace:2 }
          bind $mod+Ctrl+3 { move-column-to-workspace:3 }
          bind $mod+Ctrl+4 { move-column-to-workspace:4 }
          bind $mod+Ctrl+5 { move-column-to-workspace:5 }
          bind $mod+Ctrl+6 { move-column-to-workspace:6 }
          bind $mod+Ctrl+7 { move-column-to-workspace:7 }
          bind $mod+Ctrl+8 { move-column-to-workspace:8 }
          bind $mod+Ctrl+9 { move-column-to-workspace:9 }

          # Columns and sizing
          bind $mod+BracketLeft { consume-or-expel-left }
          bind $mod+BracketRight { consume-or-expel-right }
          bind $mod+Comma { consume-into-column }
          bind $mod+Period { expel-from-column }

          bind $mod+R { switch-preset-width }
          bind $mod+Shift+R { switch-preset-width-back }
          bind $mod+Ctrl+Shift+R { switch-preset-height }
          bind $mod+Ctrl+R { reset-window-height }

          bind $mod+F { maximize-column }
          bind $mod+Shift+F { toggle-fullscreen }
          bind $mod+M { toggle-maximize }
          bind $mod+Ctrl+F { expand-column }

          bind $mod+C { center-column }
          bind $mod+Ctrl+C { center-visible-columns }

          bind $mod+Minus { "set-column-width:-10%" }
          bind $mod+Equal { "set-column-width:+10%" }
          bind $mod+Shift+Minus { "set-window-height:-10%" }
          bind $mod+Shift+Equal { "set-window-height:+10%" }

          # Floating and tabbed
          bind $mod+V { toggle-floating }
          bind $mod+Shift+V { switch-focus-between-floating-and-tiling }
          bind $mod+W { toggle-column-tabbed }

          # Screenshots
          bind Print { spawn:grim }
          bind Shift+Print { "spawn:sh -c 'grim -g \"$(slurp)\" - | wl-copy'" }

          # Session
          bind $mod+Escape { toggle-keyboard-shortcuts-inhibit }
          bind $mod+Shift+E { quit }
          bind Ctrl+Alt+Delete { quit }
          bind $mod+Shift+P { power-off-monitors }
        '';
      };
  };
}
