{ config, lib, ... }:

let
  serve = config.nixcfg.tailscaleServe;
in
{
  options.nixcfg.tailscaleServe = lib.mkOption {
    description = "Local HTTP services to put at https://<host>.<tailnet>.ts.net:<port>.";
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          options = {
            port = lib.mkOption {
              type = lib.types.port;
              description = "HTTPS port on the tailnet.";
            };
            target = lib.mkOption {
              type = lib.types.port;
              default = config.port;
              defaultText = lib.literalExpression "port";
              description = "Port on localhost to pass requests to.";
            };
          };
        }
      )
    );
  };

  config = {
    services.tailscale.enable = true;

    assertions = [
      {
        assertion = lib.allUnique (lib.mapAttrsToList (_: s: s.port) serve);
        message = "nixcfg.tailscaleServe: two services use the same port";
      }
    ];

    # Without --bg, an address exists only while its unit runs. (The NixOS option
    # services.tailscale.serve needs a tagged host.)
    systemd.services = lib.mapAttrs' (
      name: s:
      lib.nameValuePair "${name}-tailscale-serve" {
        description = "Serve ${name} on the tailnet";
        after = [ "tailscaled.service" ];
        wants = [ "tailscaled.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = "${lib.getExe config.services.tailscale.package} serve --https=${toString s.port} http://127.0.0.1:${toString s.target}";
          Restart = "always";
          RestartSec = 5;
        };
      }
    ) serve;

    boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = true;

    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  }
  #  // (if config.networking.hostName != "jeffhyper" then {} else {
  #   systemd.services.tailscale.serviceConfig.Environment = [
  #     "PORT=${config.services.tailscale.port}"
  #     "FLAGS=--exit-node=192.168.1.200"
  #   ];
  # })
  ;
}
