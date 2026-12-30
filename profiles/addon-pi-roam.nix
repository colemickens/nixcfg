# Pi Roam, at https://<host>.<tailnet>.ts.net. Its agents can do anything cole
# can. It logs a one-time sign-in link when it starts:
#   journalctl --user -u pi-roam
{
  config,
  lib,
  pkgs,
  ...
}:

let
  port = 8799;
  pi-roam = pkgs.callPackage ../pkgs/pi-roam { };
  tailscale = lib.getExe config.services.tailscale.package;
in
{
  config = {
    home-manager.users.cole = {
      home.packages = [ pi-roam ];

      systemd.user.services.pi-roam = {
        Unit.Description = "Pi Roam server";
        Service = {
          # Roam only answers to host names it was told about.
          ExecStart = pkgs.writeShellScript "pi-roam-server" ''
            set -euo pipefail
            host="$(${tailscale} status --json | ${lib.getExe pkgs.jq} -er '.Self.DNSName | rtrimstr(".")')"
            exec ${lib.getExe pi-roam} server --port ${toString port} --public-host "$host"
          '';
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };

    # Without --bg, the address exists only while this runs. (The NixOS option
    # services.tailscale.serve needs a tagged host.)
    systemd.services.pi-roam-tailscale-serve = {
      description = "Serve Pi Roam on the tailnet";
      after = [ "tailscaled.service" ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${tailscale} serve --https=443 http://127.0.0.1:${toString port}";
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
