#!/usr/bin/env bash
# Write image.tag in a helm-charts values file only when the new tag is newer
# than the tag on the latest origin/main. Recheck after every fetch, including
# push retries, so a slower older build cannot overwrite a newer tag.
#
# Env:
#   HELM_CHARTS_DIR   checkout of arcanist-cloud/helm-charts (default: .)
#   VALUES_PATH       path relative to that checkout
#   NEW_TAG           X.Y.Z tag this build produced
#   GIT_REMOTE        default origin
#   GIT_BRANCH        default main
#   MAX_TRIES         push attempts after a rejected push (default 3)
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
charts_dir=${HELM_CHARTS_DIR:-.}
values_path=${VALUES_PATH:?VALUES_PATH is required}
new_tag=${NEW_TAG:?NEW_TAG is required}
remote=${GIT_REMOTE:-origin}
branch=${GIT_BRANCH:-main}
max_tries=${MAX_TRIES:-3}

if ! [[ "$new_tag" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::new tag '$new_tag' is not an X.Y.Z version"
  exit 1
fi

# True when $1 is strictly newer than $2 under sort -V (1.0.10 > 1.0.9).
tag_is_greater() {
  local newer=$1 older=$2
  [ "$newer" != "$older" ] || return 1
  [ "$(printf '%s\n%s\n' "$older" "$newer" | sort -V | tail -n1)" = "$newer" ]
}

read_current_tag() {
  python3 "$here/image_tag.py" read "$charts_dir/$values_path"
}

skip_unless_greater() {
  local current=$1
  if tag_is_greater "$new_tag" "$current"; then
    return 0
  fi
  echo "Skipping helm-charts write: new tag $new_tag is not greater than current tag $current in $values_path on latest $branch."
  exit 0
}

cd "$charts_dir"

git config user.name "github-actions[bot]"
git config user.email "github-actions[bot]@users.noreply.github.com"

try=1
while [ "$try" -le "$max_tries" ]; do
  # Always start from the newest remote branch so a retry cannot re-apply an
  # older tag that was committed before another deploy landed.
  git fetch "$remote" "$branch"
  git checkout -B "$branch" "$remote/$branch"
  git reset --hard "$remote/$branch"

  if [ ! -f "$values_path" ]; then
    echo "::error::$values_path is missing on latest $branch"
    exit 1
  fi

  current=$(read_current_tag)
  echo "Current image.tag in $values_path on latest $branch: $current"
  echo "New image.tag from this build: $new_tag"
  skip_unless_greater "$current"

  python3 "$here/image_tag.py" write "$values_path" "$new_tag"
  git add -- "$values_path"

  if git diff --cached --quiet; then
    echo "Skipping helm-charts write: $values_path already has image.tag $new_tag."
    exit 0
  fi

  git commit -m "chore: autopublish $(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if git push "$remote" "HEAD:$branch"; then
    echo "Wrote image.tag $new_tag to $values_path (was $current)."
    exit 0
  fi

  echo "Push to helm-charts failed (try $try of $max_tries); fetching latest $branch and rechecking image.tag."
  sleep $((try * 5))
  try=$((try + 1))
done

echo "::error::Push to helm-charts failed after $max_tries tries"
exit 1
