#!/usr/bin/env bash
# Points stacks/15-firewall/.generated in the runner's checkout at the
# controller's own copy (FIREWALL_GENERATED_DIR in the runner's .env), so the
# API key and the WireGuard key pair are read - and a new key pair is saved -
# where they are kept, never in the workspace or on GitHub.
set -euo pipefail

dir="${FIREWALL_GENERATED_DIR:-}"
if [ -z "$dir" ]; then
  echo "::error::FIREWALL_GENERATED_DIR is not set in the runner's environment (stacks/15-firewall/README.md, CI/CD)" >&2
  exit 1
fi
if [ ! -r "$dir/api.env" ]; then
  echo "::error::No readable api.env in $dir" >&2
  exit 1
fi

link="$GITHUB_WORKSPACE/stacks/15-firewall/.generated"
rm -rf "$link"
ln -s "$dir" "$link"
