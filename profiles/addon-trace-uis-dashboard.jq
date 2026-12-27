# Adapts Determinate's "Nix build farm" dashboard to VictoriaTraces, which has
# no instant metrics queries, no `<<`, and does not parse `.95`.

def total: .options.reduceOptions.calcs = ["sum"];
def totalRows:
  (.transformations[] | select(.id == "reduce") | .options.reducers) = ["sum"]
  | (.transformations[] | select(.id == "sortBy") | .options.sort[0].field) = "Total";

.panels |= map(
  select(.title | IN("Packages built more than once", "Missed lookups by cache") | not)
  | if any(.targets[]?; .metricsQueryType == "instant") then
      .targets[] |= (.metricsQueryType = "range" | .step = "1m")
      | if .title == "Command time (p95)" then
          .title = "Command time (p95, slowest minute)"
          | .options.reduceOptions.calcs = ["max"]
        elif .title == "Cache hit rate" then
          .transformations |= map(
            if .id == "joinByField" then
              { id: "reduce", options: { mode: "reduceFields", reducers: ["sum"] } },
              { id: "concatenate", options: {} }
            else . end)
        elif .type == "bargauge" then totalRows
        else total end
    else . end
)
| (.. | objects | select(has("query")) | .query | strings) |= gsub("duration, \\.95"; "duration, 0.95")
