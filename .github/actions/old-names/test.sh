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

# deleted.py: a pull request's contract (tests/deleted/pr-*.yaml) against the same base and prod. Also checks the
# names it writes for the job to look up in the other backends.
d="$here/tests/deleted"
expect_deleted() { # expect_deleted <pass|fail> <what the output must contain> <pr contract> <names it must write>
  local result=pass out names
  out=$(python "$here/deleted.py" "$d/$3" "$d/base.yaml" "$d/prod.yaml" "$d/names.out" 2>&1) || result=fail
  names=$(tr '\n' ',' < "$d/names.out")
  if [ $result = "$1" ] && grep -qF "$2" <<<"$out" && [ "$names" = "$4" ]; then
    echo "ok    deleted/$3"
  else
    echo "WRONG deleted/$3 ($result, names: $names):"
    echo "$out"
    failed=1
  fi
  rm -f "$d/names.out"
}

expect_deleted pass "Deleted names: 0" pr-moved.yaml ""
expect_deleted pass "Deleted names: 4, all marked" pr-marked.yaml "route /legacy,name fresh,name page,"
expect_deleted fail '`title` (GET /rooms/{room_id}, answer) is live in prod and was never marked as old' pr-unmarked.yaml \
  "name items,name title,"
expect_deleted fail "2 deleted name(s) were never marked" pr-unmarked.yaml "name items,name title,"

exit $failed
