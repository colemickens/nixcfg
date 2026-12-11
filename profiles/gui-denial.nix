{
  config,
  lib,
  inputs,
  ...
}:

{
  imports = [
    inputs.denial.nixosModules.default
  ];

  config = lib.mkIf (config.nixcfg.desktop.session == "denial") {
    nixcfg.desktop.wayland.enable = lib.mkDefault true;
    nixcfg.desktop.greetd.enable = lib.mkDefault true;

    programs.denial = {
      enable = true;
      plugins.enable = true;
    };

    users.users.cole.extraGroups = [ "i2c" ];
  };
}
