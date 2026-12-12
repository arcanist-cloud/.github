#!/usr/bin/env bash
# Runs check.py on the small contracts in tests/: one that must pass, and one per rule that must fail with its message.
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

expect pass "Old names are marked in" pass.yaml
expect fail '`page` (GET /rooms) is marked as old, but not what replaces it' no-replacement.yaml
expect fail "there's no \`name\` beside it" missing-replacement.yaml
expect fail '`/rooms` is marked as old too' old-replacement.yaml
expect fail 'The description of `kind` (GET /rooms) calls a name old' words.yaml

exit $failed
