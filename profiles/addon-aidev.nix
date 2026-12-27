{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

let
  hostname = "mickens.us";
in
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

    sops.secrets."cloudflare_apitoken" = {
      owner = "nginx";
      group = "nginx";
      sopsFile = ../secrets/encrypted/cloudflare_apitoken;
      format = "binary";
    };

    networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
      443
    ];

    services.nginx = {
      enable = true;
      recommendedGzipSettings = true;
      recommendedOptimisation = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;

      virtualHosts."otlp.${hostname}" = {
        listen = [
          {
            port = 443;
            addr = "0.0.0.0";
            ssl = true;
          }
          {
            port = 443;
            addr = "[::]";
            ssl = true;
          }
        ];

        addSSL = true;
        useACMEHost = hostname;
        http2 = true;

        locations = {
          # OTLP/HTTP (/v1/metrics, /v1/logs, /v1/traces)
          "/" = {
            proxyPass = "http://127.0.0.1:4318/";
          };
          # OTLP/gRPC (/opentelemetry.proto.collector.*)
          "/opentelemetry.proto.collector." = {
            extraConfig = ''
              grpc_pass grpc://127.0.0.1:4317;
            '';
          };
        };
      };
    };

    security.acme = {
      acceptTerms = true;
      defaults = {
        email = "cole.mickens@gmail.com";
        dnsProvider = "cloudflare";
        credentialFiles =
          let
            s = config.sops.secrets;
          in
          {
            CLOUDFLARE_DNS_API_TOKEN_FILE = s.cloudflare_apitoken.path;
            CLOUDFLARE_EMAIL_FILE = pkgs.writeText "cloudflare_email" "cole.mickens@gmail.com";
          };
        dnsResolver = "1.1.1.1:53";
      };
      certs."${hostname}" = {
        domain = hostname;
        extraDomainNames = [ "*.${hostname}" ];
        group = "nginx";
      };
    };
  };
}
