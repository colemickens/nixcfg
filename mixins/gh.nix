{ ... }:

{
  config = {
    home-manager.users.cole =
      { pkgs, ... }:
      {
        programs.gh = {
          enable = true;
        };
      };
  };
}
