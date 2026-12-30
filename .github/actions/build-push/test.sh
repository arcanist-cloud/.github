#!/usr/bin/env bash
# Unit tests for the tag bump, dual-registry tag list, input checks, and missing Zot secrets.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
failed=0

pass() { echo "ok    $1"; }
fail() { echo "WRONG $1"; echo "$2"; failed=1; }

# --- next_patch_tag: same arithmetic as api's build job ---
# shellcheck source=next-tag.sh
source "$here/next-tag.sh"

got=$(next_patch_tag "")
[ "$got" = "1.0.0" ] && pass "no tag → 1.0.0" || fail "no tag → 1.0.0" "got $got"

got=$(next_patch_tag "1.0.0")
[ "$got" = "1.0.1" ] && pass "1.0.0 → 1.0.1" || fail "1.0.0 → 1.0.1" "got $got"

got=$(next_patch_tag "1.0.9")
[ "$got" = "1.0.10" ] && pass "1.0.9 → 1.0.10" || fail "1.0.9 → 1.0.10" "got $got"

got=$(next_patch_tag "1.0.232")
[ "$got" = "1.0.233" ] && pass "1.0.232 → 1.0.233" || fail "1.0.232 → 1.0.233" "got $got"

got=$(next_patch_tag "2.3.0")
[ "$got" = "2.3.1" ] && pass "2.3.0 → 2.3.1" || fail "2.3.0 → 2.3.1" "got $got"

# latest_xyz_tag reads origin; point origin at a throwaway repo with mixed tags.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git init -q "$work/src"
git -C "$work/src" config user.email test@example.com
git -C "$work/src" config user.name test
echo a > "$work/src/f"
git -C "$work/src" add f
git -C "$work/src" commit -q -m a
git -C "$work/src" tag 1.0.9
git -C "$work/src" tag 1.0.10
git -C "$work/src" tag v1.0.11
git -C "$work/src" tag 1.2
git clone -q "$work/src" "$work/clone"
got=$(cd "$work/clone" && latest_xyz_tag)
[ "$got" = "1.0.10" ] && pass "latest X.Y.Z ignores v-prefix and short tags" || fail "latest X.Y.Z" "got $got"

git init -q "$work/empty"
git -C "$work/empty" config user.email test@example.com
git -C "$work/empty" config user.name test
echo a > "$work/empty/f"
git -C "$work/empty" add f
git -C "$work/empty" commit -q -m a
git clone -q "$work/empty" "$work/empty-clone"
got=$(cd "$work/empty-clone" && latest_xyz_tag)
[ -z "$got" ] && pass "no X.Y.Z tags → empty latest" || fail "no X.Y.Z tags" "got $got"

# --- image-tags.sh ---
out=$(IMAGE=api TAG=1.0.233 PUSH_ECR=true PUSH_ZOT=true bash "$here/image-tags.sh")
want=$(printf '%s\n' \
  "870219731426.dkr.ecr.us-east-1.amazonaws.com/api:1.0.233" \
  "registry.arcanist.xyz/api:1.0.233")
[ "$out" = "$want" ] && pass "both registries, default tag" || fail "both registries" "$out"

out=$(IMAGE=chat TAG=1.2.3 PUSH_ECR=true PUSH_ZOT=false bash "$here/image-tags.sh")
want="870219731426.dkr.ecr.us-east-1.amazonaws.com/chat:1.2.3"
[ "$out" = "$want" ] && pass "ECR only" || fail "ECR only" "$out"

out=$(IMAGE=chat TAG=1.2.3 PUSH_ECR=false PUSH_ZOT=true bash "$here/image-tags.sh")
want="registry.arcanist.xyz/chat:1.2.3"
[ "$out" = "$want" ] && pass "Zot only" || fail "Zot only" "$out"

out=$(IMAGE=arcanist-internal TAG=1.4.0 PUSH_ECR=true PUSH_ZOT=true IMAGE_SUFFIXES="-debug, -tools" bash "$here/image-tags.sh")
want=$(printf '%s\n' \
  "870219731426.dkr.ecr.us-east-1.amazonaws.com/arcanist-internal:1.4.0" \
  "registry.arcanist.xyz/arcanist-internal:1.4.0" \
  "870219731426.dkr.ecr.us-east-1.amazonaws.com/arcanist-internal:1.4.0-debug" \
  "registry.arcanist.xyz/arcanist-internal:1.4.0-debug" \
  "870219731426.dkr.ecr.us-east-1.amazonaws.com/arcanist-internal:1.4.0-tools" \
  "registry.arcanist.xyz/arcanist-internal:1.4.0-tools")
[ "$out" = "$want" ] && pass "suffixes on both registries" || fail "suffixes" "$out"

if IMAGE=api TAG=1.0.0 PUSH_ECR=false PUSH_ZOT=false bash "$here/image-tags.sh" >"$work/out" 2>&1; then
  fail "both registries off" "expected failure"
else
  grep -q "both false" "$work/out" && pass "both registries off fails" || fail "both registries off message" "$(cat "$work/out")"
fi

# Unknown helper step must fail: a typo would otherwise skip every step and look green.
if STEP=check-inputs bash "$here/check-step.sh" && STEP=next-tag bash "$here/check-step.sh"; then
  pass "known helper steps"
else
  fail "known helper steps" "rejected a real step"
fi
if STEP=bump-tag bash "$here/check-step.sh" >"$work/out" 2>&1; then
  fail "unknown helper step" "accepted bump-tag"
else
  grep -q "step must be" "$work/out" && pass "unknown helper step fails" || fail "unknown helper step message" "$(cat "$work/out")"
fi

# --- check-inputs.sh ---
if IMAGE=api PUSH_ECR=true PUSH_ZOT=true bash "$here/check-inputs.sh"; then
  pass "check-inputs accepts a normal call"
else
  fail "check-inputs accepts a normal call" "exited non-zero"
fi

if IMAGE= PUSH_ECR=true PUSH_ZOT=true bash "$here/check-inputs.sh" >"$work/out" 2>&1; then
  fail "empty image" "expected failure"
else
  grep -q "image name is empty" "$work/out" && pass "empty image fails" || fail "empty image message" "$(cat "$work/out")"
fi

if IMAGE=api PUSH_ECR=false PUSH_ZOT=false bash "$here/check-inputs.sh" >"$work/out" 2>&1; then
  fail "both push flags false" "expected failure"
else
  grep -q "both false" "$work/out" && pass "both push flags false fails" || fail "both push flags message" "$(cat "$work/out")"
fi

# --- require-zot.sh ---
if PUSH_ZOT=false bash "$here/require-zot.sh"; then
  pass "Zot off skips the secret check"
else
  fail "Zot off skips the secret check" "exited non-zero"
fi

if PUSH_ZOT=true ZOT_CI_USERNAME=ci ZOT_CI_PASSWORD=secret bash "$here/require-zot.sh"; then
  pass "Zot on with both secrets"
else
  fail "Zot on with both secrets" "exited non-zero"
fi

if PUSH_ZOT=true ZOT_CI_USERNAME= ZOT_CI_PASSWORD=secret bash "$here/require-zot.sh" >"$work/out" 2>&1; then
  fail "missing username" "expected failure"
else
  grep -q "ZOT_CI_USERNAME" "$work/out" && grep -q "secrets: inherit" "$work/out" \
    && pass "missing username names the secret and inherit" \
    || fail "missing username message" "$(cat "$work/out")"
fi

if PUSH_ZOT=true ZOT_CI_USERNAME=ci ZOT_CI_PASSWORD= bash "$here/require-zot.sh" >"$work/out" 2>&1; then
  fail "missing password" "expected failure"
else
  grep -q "ZOT_CI_PASSWORD" "$work/out" && pass "missing password names the secret" \
    || fail "missing password message" "$(cat "$work/out")"
fi

if PUSH_ZOT=true bash "$here/require-zot.sh" >"$work/out" 2>&1; then
  fail "both secrets missing" "expected failure"
else
  grep -q "ZOT_CI_USERNAME" "$work/out" && grep -q "ZOT_CI_PASSWORD" "$work/out" \
    && pass "both secrets missing names both" \
    || fail "both secrets missing message" "$(cat "$work/out")"
fi

exit "$failed"
