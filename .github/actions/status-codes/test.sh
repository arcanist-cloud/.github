#!/usr/bin/env bash
# Runs check.py on the small contracts in tests/, against this repo's status-codes.yaml: one that must pass, one per
# rule that must fail with its message, and the report against a contract from before the change. Then checks that
# STATUS_CODES.md's tables are what render.py writes from the yaml.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
failed=0

expect() { # expect <pass|fail> <what the output must contain> <contract in tests/> [check.py's other arguments]
  local result=pass out
  out=$(python "$here/check.py" "$here/tests/$3" "${@:4}" 2>&1) || result=fail
  if [ $result = "$1" ] && grep -qF -- "$2" <<<"$out"; then
    echo "ok    $3 ${*:4}"
  else
    echo "WRONG $3 ${*:4} ($result), wanted: $2"
    echo "$out"
    failed=1
  fi
}

expect pass "Statuses are in status-codes.yaml in" pass.yaml
expect fail "DELETE /rooms/{id} lists 410, which status-codes.yaml doesn't have" unknown-status.yaml
expect fail "GET /rooms answers 200 with success: false" success-false.yaml
expect fail 'POST /rooms/{id}/messages lists its errors only as `default`' default-only.yaml

base="$here/tests/pass-base.yaml"
expect pass '| `GET /rooms` | 503 (added) | An error | `cant-connect`; retried first: `any`; outbox: `retry` |' pass.yaml --base "$base"
expect pass '| `POST /rooms` | 502 (described differently) |' pass.yaml --base "$base"
# Unchanged rows aren't reported
out=$(python "$here/check.py" "$here/tests/pass.yaml" --base "$base")
if grep -qF '| `GET /rooms` | 401' <<<"$out" || grep -qF '| 201' <<<"$out"; then
  echo "WRONG the report lists a status that didn't change:"; echo "$out"; failed=1
else
  echo "ok    unchanged statuses left out of the report"
fi
expect pass "nothing changes for the apps" pass.yaml --base "$here/tests/pass.yaml"
expect pass '| `POST /rooms` | 201 (added) |' pass.yaml --base "$here/tests/no-such-file.yaml"

python "$here/render.py" --check || failed=1

exit $failed
