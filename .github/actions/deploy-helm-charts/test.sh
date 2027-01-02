#!/usr/bin/env bash
# Unit tests for the helm-charts image.tag guard: never write a tag that is not
# newer than the tag on latest main, including after a concurrent push.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
failed=0

pass() { echo "ok    $1"; }
fail() { echo "WRONG $1"; echo "$2"; failed=1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

write_values() {
  local path=$1 tag=$2
  mkdir -p "$(dirname "$path")"
  cat > "$path" <<EOF
image:
  tag: $tag
replicaCount: 1
mysql:
  enabled: true
  image:
    tag: 9.4.0-debian-12-r1
EOF
}

# --- image_tag.py ---
write_values "$work/values-dev.yaml" "1.0.246"
got=$(python3 "$here/image_tag.py" read "$work/values-dev.yaml")
[ "$got" = "1.0.246" ] && pass "reads top-level image.tag" || fail "reads top-level image.tag" "got $got"

python3 "$here/image_tag.py" write "$work/values-dev.yaml" "1.0.247"
got=$(python3 "$here/image_tag.py" read "$work/values-dev.yaml")
nested=$(python3 - <<PY
from pathlib import Path
text = Path("$work/values-dev.yaml").read_text()
print("9.4.0-debian-12-r1" in text)
PY
)
[ "$got" = "1.0.247" ] && [ "$nested" = "True" ] && pass "writes image.tag and leaves nested mysql tag" \
  || fail "writes image.tag" "got $got nested=$nested file=$(cat "$work/values-dev.yaml")"

if python3 "$here/image_tag.py" read "$work/missing.yaml" >"$work/out" 2>&1; then
  fail "missing file" "expected failure"
else
  pass "missing file fails"
fi

echo "image:" > "$work/no-tag.yaml"
echo "  repository: api" >> "$work/no-tag.yaml"
if python3 "$here/image_tag.py" read "$work/no-tag.yaml" >"$work/out" 2>&1; then
  fail "missing image.tag" "expected failure"
else
  grep -q "no top-level image.tag" "$work/out" && pass "missing image.tag fails" \
    || fail "missing image.tag message" "$(cat "$work/out")"
fi

# --- write-tag.sh against a local helm-charts remote ---
init_remote() {
  local tag=$1
  rm -rf "$work/origin.git" "$work/clone" "$work/seed" "$work/other" "$work/racer"
  git init -q --bare -b main "$work/origin.git"
  git init -q -b main "$work/seed"
  git -C "$work/seed" remote add origin "$work/origin.git"
  git -C "$work/seed" config user.email test@example.com
  git -C "$work/seed" config user.name test
  write_values "$work/seed/helm-charts/api/values-dev.yaml" "$tag"
  git -C "$work/seed" add helm-charts/api/values-dev.yaml
  git -C "$work/seed" commit -q -m "seed $tag"
  git -C "$work/seed" push -q origin main
  git clone -q -b main "$work/origin.git" "$work/clone"
}

remote_tag() {
  git -C "$work/origin.git" show main:helm-charts/api/values-dev.yaml | awk '/^image:/{p=1} p && /^  tag:/{print $2; exit}'
}

# Like deploy-helm-charts.yml: started outside the checkout, with a relative path to it. An absolute path would
# hide a path that's wrong once write-tag.sh is inside the checkout.
run_write() {
  local tag=$1
  (cd "$work" && HELM_CHARTS_DIR=clone VALUES_PATH=helm-charts/api/values-dev.yaml NEW_TAG="$tag" \
    bash "$here/write-tag.sh")
}

init_remote "1.0.246"
if run_write "1.0.245" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.246" ] && grep -q "not greater than current tag 1.0.246" "$work/out" \
    && pass "older tag 1.0.245 skips and leaves 1.0.246" \
    || fail "older tag skip" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "older tag skip" "exited non-zero: $(cat "$work/out")"
fi

init_remote "1.0.246"
if run_write "1.0.246" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.246" ] && grep -q "not greater than current tag 1.0.246" "$work/out" \
    && pass "same tag skips" \
    || fail "same tag skip" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "same tag skip" "exited non-zero: $(cat "$work/out")"
fi

init_remote "1.0.9"
if run_write "1.0.10" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.10" ] && pass "1.0.10 is greater than 1.0.9 under sort -V" \
    || fail "sort -V upgrade" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "sort -V upgrade" "exited non-zero: $(cat "$work/out")"
fi

init_remote "1.0.10"
if run_write "1.0.9" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.10" ] && pass "1.0.9 does not overwrite 1.0.10" \
    || fail "sort -V downgrade" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "sort -V downgrade" "exited non-zero: $(cat "$work/out")"
fi

init_remote "1.0.246"
if run_write "1.0.247" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.247" ] && pass "newer tag is written" \
    || fail "newer tag write" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "newer tag write" "exited non-zero: $(cat "$work/out")"
fi

# Recheck after another deploy lands: clone starts at 1.0.244, then origin
# moves to 1.0.246 before this job writes 1.0.245.
init_remote "1.0.244"
git clone -q -b main "$work/origin.git" "$work/other"
git -C "$work/other" config user.email test@example.com
git -C "$work/other" config user.name test
write_values "$work/other/helm-charts/api/values-dev.yaml" "1.0.246"
git -C "$work/other" commit -qam "newer 1.0.246"
git -C "$work/other" push -q origin main
if run_write "1.0.245" >"$work/out" 2>&1; then
  [ "$(remote_tag)" = "1.0.246" ] && grep -q "not greater than current tag 1.0.246" "$work/out" \
    && pass "recheck on latest main skips a stale older tag" \
    || fail "recheck skip" "remote=$(remote_tag) out=$(cat "$work/out")"
else
  fail "recheck skip" "exited non-zero: $(cat "$work/out")"
fi

# Push retry: reject the first push, land 1.0.246 on origin, then the retry
# must re-read and skip 1.0.245 instead of overwriting.
init_remote "1.0.244"
hook="$work/origin.git/hooks/pre-receive"
cat > "$hook" <<'EOF'
#!/bin/sh
# Reject the first push so write-tag.sh retries. The test then moves main
# forward before the retry fetch.
if [ ! -f "$(dirname "$0")/rejected-once" ]; then
  touch "$(dirname "$0")/rejected-once"
  echo "simulated race" >&2
  exit 1
fi
exit 0
EOF
chmod +x "$hook"
# Wrap write so that after the first rejected push we publish 1.0.246.
# write-tag.sh sleeps try*5 seconds; keep MAX_TRIES at 3.
(
  # Start the write in the background and, once the hook has rejected once,
  # push 1.0.246 from another clone before the retry fetch.
  HELM_CHARTS_DIR="$work/clone" VALUES_PATH=helm-charts/api/values-dev.yaml NEW_TAG=1.0.245 \
    bash "$here/write-tag.sh" >"$work/retry.out" 2>&1 &
  pid=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -f "$work/origin.git/hooks/rejected-once" ] && break
    sleep 0.2
  done
  git clone -q -b main "$work/origin.git" "$work/racer"
  git -C "$work/racer" config user.email test@example.com
  git -C "$work/racer" config user.name test
  write_values "$work/racer/helm-charts/api/values-dev.yaml" "1.0.246"
  git -C "$work/racer" commit -qam "newer 1.0.246"
  git -C "$work/racer" push -q origin main
  wait "$pid"
  echo $? > "$work/retry.status"
)
if [ "$(cat "$work/retry.status")" = 0 ] && [ "$(remote_tag)" = "1.0.246" ] \
  && grep -q "not greater than current tag 1.0.246" "$work/retry.out"; then
  pass "push retry rechecks latest main and skips the older tag"
else
  fail "push retry recheck" "status=$(cat "$work/retry.status") remote=$(remote_tag) out=$(cat "$work/retry.out")"
fi

if HELM_CHARTS_DIR="$work/clone" VALUES_PATH=helm-charts/api/values-dev.yaml NEW_TAG=latest \
  bash "$here/write-tag.sh" >"$work/out" 2>&1; then
  fail "non X.Y.Z tag" "expected failure"
else
  grep -q "not an X.Y.Z version" "$work/out" && pass "non X.Y.Z tag fails" \
    || fail "non X.Y.Z tag message" "$(cat "$work/out")"
fi

exit "$failed"
