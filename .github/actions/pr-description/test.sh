#!/usr/bin/env bash
# Runs check.py on the org's own PR template (unfilled, so it must fail) and on the descriptions in tests/: one filled
# in that must pass, and one per rule that must fail with its message.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
failed=0

expect() { # expect <pass|fail> <what the output must contain> <description file>
  local result=pass out
  out=$(python "$here/check.py" "$3" 2>&1) || result=fail
  if [ $result = "$1" ] && grep -qF -- "$2" <<<"$out"; then
    echo "ok    $(basename "$3"): $2"
  else
    echo "WRONG $(basename "$3") ($result), wanted: $2"
    echo "$out"
    failed=1
  fi
}

template="$here/../../../PULL_REQUEST_TEMPLATE.md"
expect fail 'Tests written: replace the "…" after "In this PR,"' "$template"
expect fail "Tests written: marked ❌, still to do." "$template"
# The template's example verdict lines are inside <!-- -->, so they don't count
expect fail "Review: no \`ponytail-review <commit>: …\` verdict line" "$template"
expect fail "Review: no \`spec-review <commit>: …\` verdict line" "$template"

expect pass "both review verdicts are filled in" "$here/tests/filled.md"
expect fail "Tests written: marked ❌, still to do." "$here/tests/not-done.md"
expect fail "Safe mid-deploy: needs a mark" "$here/tests/not-done.md"
expect fail "The Tests and Checks table is missing" "$here/tests/no-table.md"

exit $failed
