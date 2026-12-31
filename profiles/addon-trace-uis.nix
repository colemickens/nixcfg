# Web UIs to try out against the traces in VictoriaTraces (services/otlp.nix). None of
# them need a login. They listen on localhost, and tailscale serve puts them at
# https://<host>.<tailnet>.ts.net:<port>.
{ lib, pkgs, ... }:

let
  victoriaMetrics = "http://127.0.0.1:8428";
  victoriaLogs = "http://127.0.0.1:9428";
  victoriaTraces = "http://127.0.0.1:10428";

  ports = {
    grafana = 3000;
    jaeger = 16686;
  };

  # Determinate's "Nix build farm" dashboard, minus what VictoriaTraces can't do.
  nixDashboard = pkgs.runCommand "nix-dashboard" { nativeBuildInputs = [ pkgs.jq ]; } ''
    mkdir $out
    jq -f ${./addon-trace-uis-dashboard.jq} ${
      pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/DeterminateSystems/determinate-nix-opentelemetry-grafana-example/d6bad2dd6ae2965157e79c6fd19e29e0a97e9f2e/config/grafana/provisioning/dashboards/nix.json";
        hash = "sha256-4sQAr8RSUGLId6j2diUtKS9aCIPN8UxPukIpJhoKpvs=";
      }
    } > $out/nix.json
  '';

  # Newer releases use /api/v3 (2.23 does), which VictoriaTraces does not serve.
  jaegerUi = pkgs.fetchzip {
    url = "https://github.com/jaegertracing/jaeger-ui/releases/download/v2.14.0/assets.tar.gz";
    hash = "sha256-X/mGvAzoECWx+iiFgT3ZNJvUEFW38pgjPRWkGYrQJpU=";
  };
in
{
  config = {
    services.grafana = {
      enable = true;
      declarativePlugins = with pkgs.grafanaPlugins; [
        grafana-exploretraces-app
        jaeger
        prometheus
        tempo
        victoriametrics-logs-datasource
      ];
      settings = {
        server = {
          http_addr = "127.0.0.1";
          http_port = ports.grafana;
        };
        security = {
          # only encrypts data source credentials, and there are none
          secret_key = "unused";
          disable_initial_admin_creation = true;
        };
        # tailscale serve names the visitor in this header, and removes any that
        # they send themselves. Tagged devices have no user, so can't sign in.
        "auth.proxy" = {
          enabled = true;
          header_name = "Tailscale-User-Login";
          whitelist = "127.0.0.1";
        };
        # Explore needs an editor
        users.auto_assign_org_role = "Editor";
        auth.disable_login_form = true;
        analytics.reporting_enabled = false;
        dashboards.default_home_dashboard_path = "${nixDashboard}/nix.json";
      };
      provision = {
        enable = true;
        datasources.settings.datasources = [
          {
            # the dashboard refers to this uid
            uid = "tempo";
            name = "VictoriaTraces (Tempo)";
            type = "tempo";
            url = "${victoriaTraces}/select/tempo";
            isDefault = true;
          }
          {
            uid = "jaeger";
            name = "VictoriaTraces (Jaeger)";
            type = "jaeger";
            url = "${victoriaTraces}/select/jaeger";
          }
          {
            uid = "traces-logsql";
            name = "VictoriaTraces (LogsQL)";
            type = "victoriametrics-logs-datasource";
            url = victoriaTraces;
          }
          {
            uid = "victorialogs";
            name = "VictoriaLogs";
            type = "victoriametrics-logs-datasource";
            url = victoriaLogs;
          }
          {
            uid = "victoriametrics";
            name = "VictoriaMetrics";
            type = "prometheus";
            url = victoriaMetrics;
          }
        ];
        dashboards.settings.providers = [
          {
            name = "nix";
            options.path = nixDashboard;
          }
        ];
      };
    };

    # Jaeger's UI on its own, with VictoriaTraces answering its queries. It needs
    # nginx for the fallback to index.html, which tailscale serve does not have.
    services.nginx = {
      enable = true;
      recommendedGzipSettings = true;
      recommendedOptimisation = true;
      recommendedProxySettings = true;

      virtualHosts."jaeger-ui" = {
        listen = [
          {
            addr = "127.0.0.1";
            port = ports.jaeger;
          }
        ];
        root = "${jaegerUi}/jaeger-ui/build";
        locations."/".tryFiles = "$uri /index.html";
        locations."/api/".proxyPass = "${victoriaTraces}/select/jaeger/api/";
      };
    };

    nixcfg.tailscaleServe = lib.mapAttrs (_: port: { inherit port; }) ports;
  };
}
