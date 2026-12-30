{ pkgs, config, ... }:

let
  nixclean = (
    pkgs.writeShellScriptBin "nixclean" ''
      exec ${pkgs.nh}/bin/nh clean all --keep 3 --keep-since 14d --ask "$@"
    ''
  );
in
{
  config = {
    environment.systemPackages = [
      (pkgs.symlinkJoin {
        name = "cole-custom-commands";
        paths = [
          nixclean
        ];
      })
    ];
  };
}
