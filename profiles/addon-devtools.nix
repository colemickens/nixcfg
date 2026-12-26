{ inputs, ... }:

{
  config = {
    home-manager.users.cole =
      { pkgs, config, ... }@hm:
      {
        programs.gh = {
          enable = true;
          extensions = [
            pkgs.gh-actions-lock
          ];
        };
        home = {
          packages = with pkgs; [
            alejandra
            nil
            nixd
            nixfmt
            nixpkgs-review

            gh
            keepass-diff

            dfmt
            jless
            frogmouth

            mergiraf

            inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.mercat
          ];
          sessionVariables = {
            ENVRC_USE_FLAKE = 1;
          };
        };
      };
  };
}
