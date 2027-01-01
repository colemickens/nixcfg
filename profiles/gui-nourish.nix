# Nourish, a Wayland compositor with an infinite canvas. Upstream calls it "y5".
# It has its own launcher, panel, settings (Super+Tab) and lock screen (Super+L).
{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  nourishPkg = pkgs.callPackage ../pkgs/nourish { src = inputs.nourish; };

  # Must match `xdg.portal.config` below, which wants it in lowercase.
  desktopName = "Y5Compositor";

  # Nourish does not start without this file, and needs every field. These are
  # upstream's defaults, except for `capture_encoder`.
  settings = (pkgs.formats.json { }).generate "nourish-settings.json" {
    version = 5;
    renderer = "vulkan";
    renderer_fallback = true;
    renderer_sync = "infence";
    hdr = false;
    depth = 8;
    vrr = false;
    render_node = "/dev/dri/renderD128";
    scanout_node = ""; # find the one with a monitor
    desktop_name = desktopName;
    log_level = "info,warn,error";
    vk_diag = "";
    capture_encoder = "mesa"; # not NVIDIA
    capture_codec = "av1";
    capture_quality = "optimized";
    capture_refresh_rate_max = 120;
    capture_background_encoder = "ffmpeg";
    capture_nvenc_allow_readback_fallback = false;
    capture_variable_frame_rate = false;
    priority = "realtime"; # through rtkit
  };

  session = pkgs.writeShellScript "nourish-session" ''
    # Get the login shell's environment, as niri-session does.
    if [ "''${1:-}" != "-l" ]; then
      exec "$SHELL" -l -c "exec $0 -l"
    fi

    if systemctl --user -q is-active nourish.service; then
      echo "A Nourish session is already running." >&2
      exit 1
    fi

    # Nourish saves changes from its settings window to this file, so only create it.
    settings="''${XDG_CONFIG_HOME:-$HOME/.config}/y5.compositor/settings.json"
    if [ ! -e "$settings" ]; then
      install -Dm644 ${settings} "$settings"
    fi

    systemctl --user reset-failed
    unset WAYLAND_DISPLAY DISPLAY
    systemctl --user unset-environment WAYLAND_DISPLAY DISPLAY
    dbus-update-activation-environment --systemd --all

    systemctl --user --wait start nourish.service

    systemctl --user start --job-mode=replace-irreversibly nourish-shutdown.target
    systemctl --user unset-environment WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP
  '';

  sessionPackage =
    pkgs.writeTextDir "share/wayland-sessions/nourish.desktop" ''
      [Desktop Entry]
      Name=Nourish
      Comment=Wayland compositor with an infinite canvas
      Exec=${session}
      Type=Application
      DesktopNames=${desktopName}
    ''
    // {
      providedSessions = [ "nourish" ];
    };
in
{
  config = lib.mkIf (config.nixcfg.desktop.session == "nourish") {
    nixcfg.desktop.wayland.enable = lib.mkDefault true;
    nixcfg.desktop.greetd.enable = lib.mkDefault true;

    environment.systemPackages = [ nourishPkg ];

    services.displayManager.sessionPackages = [ sessionPackage ];
    services.displayManager.defaultSession = lib.mkDefault "nourish";

    systemd.user.services.nourish = {
      description = "Nourish Wayland compositor";
      bindsTo = [ "graphical-session.target" ];
      before = [
        "graphical-session.target"
        "xdg-desktop-autostart.target"
      ];
      wants = [
        "graphical-session-pre.target"
        "xdg-desktop-autostart.target"
      ];
      after = [ "graphical-session-pre.target" ];
      # Restarting the compositor ends the session.
      restartIfChanged = false;
      # Keep the PATH from nourish-session, which the launched apps need.
      enableDefaultPath = false;
      environment = {
        XDG_CURRENT_DESKTOP = desktopName;
        XDG_SESSION_TYPE = "wayland";
      };
      serviceConfig = {
        Slice = "session.slice";
        Type = "exec";
        ExecStart = lib.getExe nourishPkg;
        # Nourish does not tell systemd when it is ready. Without this,
        # graphical-session.target's services start before its socket exists.
        ExecStartPost = pkgs.writeShellScript "nourish-wait-ready" ''
          for _ in {1..150}; do
            kill -0 "$MAINPID" 2>/dev/null || exit 1
            systemctl --user show-environment | grep -q '^WAYLAND_DISPLAY=.' && exit 0
            sleep 0.1
          done
          echo "WAYLAND_DISPLAY is still not set, going on without it" >&2
        '';
      };
    };
    systemd.user.targets.nourish-shutdown = {
      description = "Shut down the running Nourish session";
      conflicts = [
        "graphical-session.target"
        "graphical-session-pre.target"
      ];
      after = [
        "graphical-session.target"
        "graphical-session-pre.target"
      ];
      unitConfig = {
        DefaultDependencies = false;
        StopWhenUnneeded = true;
      };
    };

    home-manager.users.cole.home.pointerCursor = {
      enable = true;
      name = "macOS-White";
      package = pkgs.apple-cursor;
      size = 24;
      gtk.enable = true;
      x11.enable = true;
    };

    # The lock screen checks the password with this service.
    security.pam.services.y5-lock = { };
    # What nixpkgs turns on for other compositors (programs/wayland/wayland-session.nix).
    programs.dconf.enable = lib.mkDefault true;
    programs.xwayland.enable = lib.mkDefault true;
    security.polkit.enable = true;
    services.graphical-desktop.enable = true;
    services.xserver.desktopManager.runXdgAutostartIfNone = lib.mkDefault true;

    # Nourish has no polkit agent of its own.
    security.soteria.enable = true;
    services.gnome.gnome-keyring.enable = lib.mkDefault true;

    xdg.portal = {
      enable = lib.mkDefault true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.${lib.toLower desktopName} = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.Secret" = "gnome-keyring";
      };
    };
  };
}
