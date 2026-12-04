#!/usr/bin/env bash
set -euo pipefail

jj restore --from @-- flake.lock
nix flake lock
jj squash
jj squash -r @-
