#!/usr/bin/env bash
# Runs check.py on the small contracts in tests/, against this repo's STATUS_CODES.md: one that must pass, and one per
# rule that must fail with its message.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
failed=0

expect() { # expect <pass|fail> <what the output must contain> <contract in tests/>
  local result=pass out
  out=$(python "$here/check.py" "$here/tests/$3" 2>&1) || result=fail
  if [ $result = "$1" ] && grep -qF "$2" <<<"$out"; then
    echo "ok    $3"
  else
    echo "WRONG $3 ($result):"
    echo "$out"
    failed=1
  fi
}

expect pass "Statuses are in STATUS_CODES.md in" pass.yaml
expect fail "DELETE /rooms/{id} lists 410, which STATUS_CODES.md doesn't have" unknown-status.yaml
expect fail "GET /rooms answers 200 with success: false" success-false.yaml
expect fail 'POST /rooms/{id}/messages lists its errors only as `default`' default-only.yaml

exit $failed
