# Grafana "Nix build farm" dashboard on VictoriaTraces: open problems

Work in progress. Update this as things change. Started 2026-12-26. VictoriaTraces (VT) 0.13.0 and Grafana 13.4.1, on zeph.

- Source: https://github.com/DeterminateSystems/determinate-nix-opentelemetry-grafana-example
  (`config/grafana/provisioning/dashboards/nix.json`, pinned at d6bad2dd). GitHub shows no license.
- Our patch: [addon-trace-uis-dashboard.jq](addon-trace-uis-dashboard.jq), applied by
  [addon-trace-uis.nix](addon-trace-uis.nix).
- The dashboard is written for Tempo. VT implements only part of Tempo's API.

## Broken: cache panels

"Cache hit rate" and "Where store paths came from" are wrong. Ignore them.

- They count `SubstitutionGoal` spans with `nix.build.status = "Substituted"`.
- No stored span had `nix.build.status` at all. There were about 20,000
  `SubstitutionGoal` spans, and none matched.
- That was Determinate Nix 3.25.0. **3.26.0 does not fix it**: early in the first
  CI runs on 3.26.0 (`6e720f7a`), 0 of 83 `SubstitutionGoal`, 0 of 31 `Substitute`
  and 0 of 7 `Build` spans had it.
- Determinate's docs list `nix.build.status` for `Substitute` and `Build`:
  https://docs.determinate.systems/determinate-nix/opentelemetry/
- "Recent failures" and the version columns may lack attributes too. Not checked.

To recheck on a newer version (LogsQL, in vmui or Grafana Explore):

    name:="SubstitutionGoal" | stats by ("span_attr:nix.build.status") count()

Next step: raise it with DetSys.

## VictoriaTraces gaps we work around

| Gap | Workaround | Upstream |
|---|---|---|
| `quantile_over_time(duration, .95)` returns 400 | `0.95` | issue 327, fix open in PR 328 |
| No `<<` operator | removed "Missed lookups by cache" | issue 186 |
| No instant metrics (`/api/metrics/query`) | range query, summed in Grafana | no issue found; worth filing |

Issues are at https://github.com/VictoriaMetrics/VictoriaTraces/issues

- "Command time (p95)" shows the slowest minute, not the p95 of the whole range,
  because percentiles can't be summed.
- "Packages built more than once" is removed. It needs instant queries.
- Also possibly relevant: issue 319 (wrong counts with `||`) and issue 362
  (`select()` ignored in search, which "Recent failures" uses).

## To do

- [ ] Look at the dashboard in a browser. Only its queries have been tested.
- [x] Recheck `nix.build.status` on 3.26.0: still missing.
- [ ] Raise the missing `nix.build.status` with DetSys.
- [ ] File the instant-query issue with VictoriaTraces.
- [ ] Maybe send `.95` -> `0.95` to the DetSys repo. It works in both.

## State on zeph (2026-12-27)

- Deployed from nixcfg `main` (`fd2a29ef`). The collector, Grafana and Jaeger UI
  now run as normal services, and CI traces are being stored.
- Grafana: https://zeph.skunk-cloud.ts.net:3000 (the dashboard is "Nix build farm")
- Jaeger UI: https://zeph.skunk-cloud.ts.net:16686
- VictoriaTraces: http://zeph:10428/select/vmui/
- To stop storing traces: `sudo systemctl stop opentelemetry-collector`. CI then
  gets a 502, warns, and carries on. A reboot or a deploy starts it again.
