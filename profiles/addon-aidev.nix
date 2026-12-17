{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  config = {
    home-manager.users.cole =
      { pkgs, ... }:
      {
        programs.t3code = {
          enable = true;
          package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.t3code;
          server = {
            enable = true;
            extraArgs = [
              "--host"
              "0.0.0.0"
              "--port"
              "3773"
            ];
          };
        };
      };
  };
}
