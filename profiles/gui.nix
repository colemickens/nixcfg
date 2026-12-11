{
  pkgs,
  lib,
  inputs,
  ...
}:

{
  imports = [
    ./interactive.nix # includes core.nix (which imports hm)
    ./commands-gui.nix

    ./gui-wayland.nix
    ./gui-cosmic.nix
    ./gui-denial.nix
    ./gui-gpui-shell.nix
    ./gui-biri-gpui-shell.nix
    ./gui-tidewm-gpui-shell.nix

    ../mixins/greetd.nix
    ../mixins/hw-steelseries-aerox3.nix

    ../mixins/fonts.nix
    ../mixins/ghostty.nix
    ../mixins/mpv.nix
    ../mixins/pipewire.nix
  ];

  options.nixcfg.desktop.session = lib.mkOption {
    type = lib.types.enum [
      "cosmic"
      "biri"
      "tidewm"
      "denial"
    ];
    default = "cosmic";
    description = "Desktop session for this system or specialisation.";
  };

  config = {
    hardware.bluetooth = {
      enable = true;
      package = pkgs.bluez-experimental;
      powerOnBoot = true;
      settings = {
        General = {
          Experimental = true;
        };
        Policy = {
          AutoEnable = true;
        };
      };
    };

    environment.variables = {
      # better fonts:
      # https://web.archive.org/web/20230921201835/https://old.reddit.com/r/linux_gaming/comments/16lwgnj/is_it_possible_to_improve_font_rendering_on_linux/
      FREETYPE_PROPERTIES = "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0";
    };

    programs.noisetorch.enable = true;

    home-manager.users.cole =
      { pkgs, config, ... }@hm:

      let
        xdgFirefoxApp = profile: icon: hidden: ''
          [Desktop Entry]
          Actions=new-private-window;new-window;profile-manager-window
          Categories=Network;WebBrowser
          Exec=firefox -P ${profile} --name firefox %U
          GenericName=Web Browser
          Icon=${icon}
          MimeType=text/html;text/xml;application/xhtml+xml;application/vnd.mozilla.xul+xml;x-scheme-handler/http;x-scheme-handler/https
          Name=${profile}
          StartupNotify=true
          StartupWMClass=firefox
          Terminal=false
          Type=Application
          Version=1.4
          Hidden=${builtins.toString hidden}
          NoDisplay=${builtins.toString hidden}

          [Desktop Action new-private-window]
          Exec=firefox-nightly --private-window %U
          Name=New Private Window

          [Desktop Action new-window]
          Exec=firefox-nightly --new-window %U
          Name=New Window

          [Desktop Action profile-manager-window]
          Exec=firefox-nightly --ProfileManager
          Name=Profile Manager
        '';
      in
      {
        home.sessionVariables = {
          BROWSER = "firefox";
        };

        xdg.dataFile."applications/firefox-default.desktop".text = xdgFirefoxApp "default" "firefox" false;
        xdg.dataFile."applications/firefox-detsys.desktop".text =
          xdgFirefoxApp "detsys" "web-browser"
            false;
        xdg.dataFile."applications/firefox-private.desktop".text =
          xdgFirefoxApp "private" "web-browser"
            false;
        xdg.dataFile."applications/firefox.desktop".text = xdgFirefoxApp "none" "firefox" true;

        services = {
          pass-secret-service = {
            enable = true;
            # verbose = true;
            # copied from profiles/interactive -> PASSWORD_STORE_DIR
            storePath = "${hm.config.xdg.dataHome}/password-store";
          };
          gpg-agent.pinentry.package = pkgs.pinentry-egui;
          gpg-agent.pinentry.program = "pinentry-egui";
        };

        home.packages = with pkgs; [
          # browsers
          firefox-bin
          google-chrome

          easyeffects

          # misc tools/utils
          brightnessctl
          evince
          freerdp
          pinta
          krita

          zed-editor

          # video/audio
          glide-media-player
          vlc
          spot
          inputs.spotifast.packages.${pkgs.stdenv.hostPlatform.system}.default

          qbittorrent
          lxqt.pcmanfm-qt

          # pipewire/pulseaudio
          pwvucontrol
          # qpwgraph
          # helvum

          keepassxc
        ];
      };
  };
}
