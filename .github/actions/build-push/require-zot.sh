#!/usr/bin/env bash
# Fail with a clear message when a Zot push is requested but the org secrets are missing.
# Callers pass the secrets with `secrets: inherit`. Empty means the secret is unset or the caller
# forgot to inherit.
#
# Env:
#   PUSH_ZOT           true/false (default true)
#   ZOT_CI_USERNAME    org secret
#   ZOT_CI_PASSWORD    org secret
set -euo pipefail

PUSH_ZOT=${PUSH_ZOT:-true}
if [ "$PUSH_ZOT" != true ]; then
  exit 0
fi

missing=()
[ -n "${ZOT_CI_USERNAME:-}" ] || missing+=("ZOT_CI_USERNAME")
[ -n "${ZOT_CI_PASSWORD:-}" ] || missing+=("ZOT_CI_PASSWORD")

if [ ${#missing[@]} -gt 0 ]; then
  echo "::error::push_zot is true but ${missing[*]} is empty. Create the org secrets ZOT_CI_USERNAME and ZOT_CI_PASSWORD, grant this repository access to them, and call the workflow with secrets: inherit."
  exit 1
fi
