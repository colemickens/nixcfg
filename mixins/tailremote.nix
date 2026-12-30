{ pkgs, ... }:

# Remote desktop in a browser, at https://<host>.<tailnet>.ts.net:7443.
# Every device that the tailnet's ACLs let in can control the desktop:
# TailRemote does not ask for a password or for approval.
let
  tailremote = pkgs.callPackage ../pkgs/tailremote { };
in
{
  config = {
    environment.systemPackages = [ tailremote ];

    systemd.packages = [ tailremote ];
    systemd.user.services.tailremote-host.wantedBy = [ "graphical-session.target" ];

    # TailRemote runs `tailscale serve` as the user.
    services.tailscale.extraSetFlags = [ "--operator=cole" ];
  };
}
