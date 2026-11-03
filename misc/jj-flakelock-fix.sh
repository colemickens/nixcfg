#!/usr/bin/env bash
set -euo pipefail

jj restore --from @-- flake.lock
jj new
nix flake lock
jj squash
jj squash -r @-
