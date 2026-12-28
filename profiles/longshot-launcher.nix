{
  lib,
  appimageTools,
  fetchurl,
}:

let
  pname = "longshot-launcher";
  version = "2.3.0";

  src = fetchurl {
    url = "https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases/download/v${version}/LongshotLauncher-v${version}-x86_64.AppImage";
    hash = "sha256-eS8eeRmY33piPWXYZEEIIY5WAc8Bmo2efzDUOgFA/DI=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs =
    pkgs: with pkgs; [
      alsa-lib
      fontconfig
      libdecor
      libglvnd
      libx11
      libxcursor
      libxi
      libxkbcommon
      libxrandr
      pipewire
      udev
      vulkan-loader
      wayland
    ];

  extraInstallCommands = ''
    install -m 444 -D ${appimageContents}/longshot-launcher.desktop $out/share/applications/${pname}.desktop
    substituteInPlace $out/share/applications/${pname}.desktop \
      --replace-fail 'Exec=LongshotLauncher' 'Exec=${pname}'
    install -m 444 -D ${appimageContents}/longshot-launcher.png $out/share/icons/hicolor/512x512/apps/longshot-launcher.png
  '';

  meta = {
    description = "Launcher for the Longshot static recompilation project";
    homepage = "https://longshot.magicbean.dev/";
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
