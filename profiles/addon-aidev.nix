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
              "::"
              "--port"
              "3773"
            ];
          };
        };
      };

    # The web UIs are served on every interface, but the firewall only lets
    # tailscale0 reach them. -enableTCP6 makes them listen on IPv6 as well.
    services.victoriametrics = {
      enable = true;
      listenAddress = ":8428";
      extraOptions = [ "-enableTCP6" ];
    };

    services.victorialogs = {
      enable = true;
      listenAddress = ":9428";
      extraOptions = [ "-enableTCP6" ];
    };

    services.victoriatraces = {
      enable = true;
      listenAddress = ":10428";
      extraOptions = [ "-enableTCP6" ];
    };

    services.opentelemetry-collector = {
      enable = true;
      package = pkgs.opentelemetry-collector-contrib;
      settings = {
        receivers.otlp.protocols = {
          grpc.endpoint = "127.0.0.1:4317";
          http.endpoint = "127.0.0.1:4318";
        };

        processors = {
          batch = {
            send_batch_size = 1024;
            timeout = "1s";
            send_batch_max_size = 2048;
          };
          deltatocumulative = {
            max_stale = "5m";
          };
        };

        exporters = {
          "otlphttp/victoriametrics" = {
            metrics_endpoint = "http://127.0.0.1:8428/opentelemetry/v1/metrics";
            compression = "gzip";
            encoding = "proto";
            tls.insecure = true;
          };
          "otlphttp/victorialogs" = {
            logs_endpoint = "http://127.0.0.1:9428/insert/opentelemetry/v1/logs";
            compression = "gzip";
            encoding = "proto";
            tls.insecure = true;
          };
          "otlphttp/victoriatraces" = {
            traces_endpoint = "http://127.0.0.1:10428/insert/opentelemetry/v1/traces";
            compression = "gzip";
            encoding = "proto";
            tls.insecure = true;
          };
        };

        service.pipelines = {
          metrics = {
            receivers = [ "otlp" ];
            processors = [
              "deltatocumulative"
              "batch"
            ];
            exporters = [ "otlphttp/victoriametrics" ];
          };
          logs = {
            receivers = [ "otlp" ];
            processors = [ "batch" ];
            exporters = [ "otlphttp/victorialogs" ];
          };
          traces = {
            receivers = [ "otlp" ];
            processors = [ "batch" ];
            exporters = [ "otlphttp/victoriatraces" ];
          };
        };
      };
    };

    # CI sends traces to https://<host>.<tailnet>.ts.net:4318. Without --bg, the
    # address exists only while this runs.
    systemd.services.otlp-tailscale-serve = {
      description = "Serve the OpenTelemetry collector on the tailnet";
      after = [ "tailscaled.service" ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${lib.getExe config.services.tailscale.package} serve --https=4318 http://127.0.0.1:4318";
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
