#!/usr/bin/env bash
# Fail before the version tag is created when the caller asked for a build that cannot be pushed.
#
# Env:
#   IMAGE      image name (required, non-empty)
#   PUSH_ECR   true/false (default true)
#   PUSH_ZOT   true/false (default true)
set -euo pipefail

PUSH_ECR=${PUSH_ECR:-true}
PUSH_ZOT=${PUSH_ZOT:-true}

if [ -z "${IMAGE:-}" ]; then
  echo "::error::image name is empty. Pass inputs.image or leave it unset to use the repository name."
  exit 1
fi

if [ "$PUSH_ECR" != true ] && [ "$PUSH_ZOT" != true ]; then
  echo "::error::push_ecr and push_zot are both false. Turn at least one registry on."
  exit 1
fi
