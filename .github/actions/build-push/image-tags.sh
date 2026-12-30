#!/usr/bin/env bash
# Print the fully qualified image tags for one build, one per line, so a single buildx build can
# push the same digest to every registry that is turned on.
#
# Env:
#   IMAGE            repository name in each registry (required)
#   TAG              X.Y.Z version (required)
#   PUSH_ECR         true/false (default true)
#   PUSH_ZOT         true/false (default true)
#   IMAGE_SUFFIXES   optional comma- or newline-separated suffixes, e.g. -debug
#                    Each suffix is appended to TAG: 1.2.3 + -debug → 1.2.3-debug
set -euo pipefail

ECR_REGISTRY=870219731426.dkr.ecr.us-east-1.amazonaws.com
ZOT_REGISTRY=registry.arcanist.xyz

: "${IMAGE:?IMAGE is required}"
: "${TAG:?TAG is required}"
PUSH_ECR=${PUSH_ECR:-true}
PUSH_ZOT=${PUSH_ZOT:-true}
IMAGE_SUFFIXES=${IMAGE_SUFFIXES:-}

if [ "$PUSH_ECR" != true ] && [ "$PUSH_ZOT" != true ]; then
  echo "push_ecr and push_zot are both false: nothing to tag." >&2
  exit 1
fi

emit_for_tag() {
  local version=$1
  if [ "$PUSH_ECR" = true ]; then
    echo "${ECR_REGISTRY}/${IMAGE}:${version}"
  fi
  if [ "$PUSH_ZOT" = true ]; then
    echo "${ZOT_REGISTRY}/${IMAGE}:${version}"
  fi
}

emit_for_tag "$TAG"

# Split on commas and newlines; trim surrounding space; skip empty pieces.
suffixes=$(printf '%s' "$IMAGE_SUFFIXES" | tr ',' '\n')
while IFS= read -r suffix || [ -n "$suffix" ]; do
  suffix=$(printf '%s' "$suffix" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
  [ -z "$suffix" ] && continue
  emit_for_tag "${TAG}${suffix}"
done <<< "$suffixes"
