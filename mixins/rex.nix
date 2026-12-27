{ inputs, ... }:

# Personal rex server, as a systemd user service on the default unix socket.
# Connect from elsewhere over ssh: `rex -S ssh://cole@<host> ls`.
# After an update, the old server keeps running (a restart ends its sessions):
#   systemctl --user restart rex
{
  config = {
    home-manager.users.cole = {
      imports = [ inputs.rex.homeManagerModules.default ];

      services.rex.enable = true;
      services.rex.tailscale.enable = true;
    };
  };
}
