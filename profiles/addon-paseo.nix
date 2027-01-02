# Paseo's web UI, at https://<host>.<tailnet>.ts.net:6767. Its agents can do
# anything cole can, so set a password: paseo daemon set-password
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  port = 6767;
  paseo = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo;
  tailscale = lib.getExe config.services.tailscale.package;
in
{
  config = {
    home-manager.users.cole = {
      home.packages = [ paseo ];

      systemd.user.services.paseo = {
        Unit.Description = "Paseo daemon and web UI";
        Service = {
          Environment = [
            "PASEO_LISTEN=127.0.0.1:${toString port}"
            "PASEO_WEB_UI_ENABLED=true"
            "PASEO_RELAY_ENABLED=false"
            # where agents find claude, codex, git, etc.
            "PATH=/run/wrappers/bin:/etc/profiles/per-user/cole/bin:/run/current-system/sw/bin"
          ];
          # Paseo only answers to host names it was told about.
          ExecStart = pkgs.writeShellScript "paseo-daemon" ''
            set -euo pipefail
            PASEO_HOSTNAMES="$(${tailscale} status --json | ${lib.getExe pkgs.jq} -er '.Self.DNSName | rtrimstr(".")')"
            export PASEO_HOSTNAMES
            exec ${lib.getExe paseo} daemon run
          '';
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };

    nixcfg.tailscaleServe.paseo.port = port;
  };
}
