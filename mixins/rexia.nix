{ pkgs, inputs, ... }:

# Native Linux client for the rex server in ./rex.nix.
{
  config = {
    # Installed system-wide, not with home-manager, so that polkit finds the
    # policy that lets it forward privileged local ports.
    environment.systemPackages = [
      inputs.rexia.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
