#!/usr/bin/env bash
# Patch-bump the newest X.Y.Z git tag, the same way api's build job does, then create the new tag
# through the GitHub API. Nothing is written to .git: a Docker action's `git fetch` used to leave
# root-owned refs that broke the next job on the same self-hosted runner.
#
# Rules (unchanged): newest tag matching ^[0-9]+\.[0-9]+\.[0-9]+$, patch + 1, 1.0.0 when there is
# none, no "v" prefix. A race with another merge fails loudly (HTTP 422).
#
# Usage: GH_TOKEN=... GITHUB_REPOSITORY=owner/repo GITHUB_SHA=... [GITHUB_OUTPUT=...] next-tag.sh
# Prints the new tag. When GITHUB_OUTPUT is set, also writes tag=<new tag>.
next_patch_tag() {
  local latest=$1
  if [ -z "$latest" ]; then
    echo 1.0.0
  else
    echo "$latest" | awk -F. '{print $1"."$2"."$3+1}'
  fi
}

latest_xyz_tag() {
  # grep exits 1 when nothing matches; `|| true` keeps a repo with no X.Y.Z tag on the 1.0.0 path.
  git ls-remote --tags --refs origin 'refs/tags/*' | sed 's#.*refs/tags/##' \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n1 || true
}

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  return 0
fi

set -euo pipefail

: "${GH_TOKEN:?GH_TOKEN is required to create the version tag}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${GITHUB_SHA:?GITHUB_SHA is required}"

latest=$(latest_xyz_tag)
tag=$(next_patch_tag "$latest")
echo "Latest tag: ${latest:-none}; new tag: $tag"
curl -fsS -X POST "https://api.github.com/repos/${GITHUB_REPOSITORY}/git/refs" \
  -H "Authorization: Bearer ${GH_TOKEN}" -H "Accept: application/vnd.github+json" \
  -d "{\"ref\":\"refs/tags/${tag}\",\"sha\":\"${GITHUB_SHA}\"}" >/dev/null
echo "$tag"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "tag=$tag" >> "$GITHUB_OUTPUT"
fi
