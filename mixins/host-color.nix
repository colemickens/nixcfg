{ lib, ... }:

{
  options.nixcfg.common.hostColor = lib.mkOption {
    type = lib.types.str;
    default = "cyan";
    description = "Accent color used to identify this host in shell prompts and status bars.";
  };
}
