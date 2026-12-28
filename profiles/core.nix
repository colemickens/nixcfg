{ lib, ... }:

{
  imports = [
    ./user-cole.nix
    ./hm.nix

    ../mixins/common.nix

    ../mixins/sshd.nix
    ../mixins/gpg-agent.nix
    ../mixins/tailscale.nix

    ../mixins/cargo.nix
  ];

  config = {
    environment.variables.NH_OS_FLAKE = lib.mkDefault "github:colemickens/nixcfg";
  };
}
