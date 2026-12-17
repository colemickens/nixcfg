#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: setup-tailscale-oidc.sh [-R OWNER/REPO]

Interactively prompts for Tailscale OIDC federated identity credentials and
configures the TS_OIDC_CLIENT_ID and TS_OIDC_AUDIENCE GitHub Actions secrets
using the GitHub CLI (gh).

Options:
  -R, --repo OWNER/REPO   Target GitHub repository (defaults to current repo)
  -h, --help              Show this help message
EOF
}

repo=""
while [ $# -gt 0 ]; do
  case "$1" in
    -R|--repo)
      if [ $# -lt 2 ]; then
        echo "error: $1 requires an OWNER/REPO argument" >&2
        exit 2
      fi
      repo="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v gh >/dev/null 2>&1; then
  echo "error: gh CLI not found in PATH" >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "error: gh CLI is not authenticated (run: gh auth refresh -h github.com)" >&2
  exit 1
fi

repo_args=()
if [ -n "$repo" ]; then
  repo_args=(-R "$repo")
fi

target_repo="$(gh repo view "${repo_args[@]}" --json nameWithOwner -q .nameWithOwner)"

cat <<EOF
Configuring Tailscale OIDC GitHub Actions secrets for: ${target_repo}

Create a Federated Identity credential in Tailscale Admin Console:
  Settings -> Trust credentials -> Credential -> Federated identity
    Issuer:  https://token.actions.githubusercontent.com
    Subject: repo:${target_repo}:* (or restrict to specific branches/refs)
    Scope:   auth_keys (write) with tag:ci

EOF

existing="$(gh secret list --app actions "${repo_args[@]}" --json name -q '.[].name' | grep -E '^TS_OIDC_(CLIENT_ID|AUDIENCE)$' || true)"
if [ -n "$existing" ]; then
  echo "Currently configured secrets:"
  while IFS= read -r name; do
    printf '  %s\n' "$name"
  done <<< "$existing"
  echo
fi

prompt_nonempty() {
  local prompt="$1"
  local value=""
  while [ -z "$value" ]; do
    if ! read -r -p "$prompt" value; then
      echo >&2
      echo "Aborted." >&2
      exit 1
    fi
    # trim leading/trailing whitespace
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    if [ -z "$value" ]; then
      echo "Value cannot be empty. Press Ctrl-C to abort." >&2
    fi
  done
  printf '%s' "$value"
}

client_id="$(prompt_nonempty "TS_OIDC_CLIENT_ID (Tailscale federated identity client ID): ")"
audience="$(prompt_nonempty "TS_OIDC_AUDIENCE (Tailscale federated identity audience): ")"

printf '%s' "$client_id" | gh secret set TS_OIDC_CLIENT_ID --app actions "${repo_args[@]}"
printf '%s' "$audience" | gh secret set TS_OIDC_AUDIENCE --app actions "${repo_args[@]}"

echo
echo "Updated GitHub Actions secrets on ${target_repo}:"
gh secret list --app actions "${repo_args[@]}" | grep -E '^TS_OIDC_(CLIENT_ID|AUDIENCE)[[:space:]]'
