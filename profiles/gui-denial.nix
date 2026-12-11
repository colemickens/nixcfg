{
  config,
  lib,
  inputs,
  ...
}:

let
  cfg = config.nixcfg.desktop.denial;
in
{
  imports = [
    inputs.denial.nixosModules.default
  ];

  options = {
    nixcfg.desktop.denial = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to enable the Denial desktop environment profile.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    nixcfg.desktop.wayland.enable = lib.mkDefault true;
    nixcfg.desktop.greetd.enable = lib.mkDefault true;

    programs.denial = {
      enable = true;
      plugins.enable = true;
    };

    users.users.cole.extraGroups = [ "i2c" ];
  };
}
