{ pkgs, lib, ... }:

{
  config = {
    # try to enable gnupg's udev rules
    # to allow it to do ccid stuffs
    hardware.gpgSmartcards.enable = true;

    # pull in yubikey udev rules too
    # TODO: hardware.gpgSmartcards should maybe cover this?
    services.udev.packages = [ pkgs.yubikey-personalization ];

    # NOTE(colemickens): enable pcscd for CCID
    services.pcscd.enable = true;

    home-manager.users.cole =
      { pkgs, ... }@hm:
      {
        programs.gpg.enable = true;
        programs.gpg.homedir = "${hm.config.xdg.dataHome}/gnupg";
        home.file."${hm.config.programs.gpg.homedir}/.keep".text = "";
        home.packages = [
          pkgs.yubikey-personalization
        ]
        ++ (lib.optionals (pkgs.stdenv.hostPlatform.system == pkgs.stdenv.buildPlatform.system) [
          pkgs.yubikey-manager
          pkgs.yubico-piv-tool
        ]);

        programs.gpg.scdaemonSettings = {
          disable-ccid = true;
        };

        services.gpg-agent = {
          enable = true;
          enableSshSupport = true;
          enableExtraSocket = true;
          extraConfig = ''
            # enable-ssh-support
            allow-preset-passphrase
          '';
          pinentry.package = pkgs.pinentry-egui;
          pinentry.program = "pinentry-egui";
          defaultCacheTtl = 34560000;
          defaultCacheTtlSsh = 34560000;
          maxCacheTtl = 34560000;
          maxCacheTtlSsh = 34560000;
        };
      };
  };
}
