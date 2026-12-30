#!/usr/bin/env bash
# Fail when the composite action is called with an unknown step. Without this, a typo skips every
# step and the action looks green.
#
# Env:
#   STEP  check-inputs, require-zot, next-tag, or image-tags
set -euo pipefail

case "${STEP:-}" in
  check-inputs|require-zot|next-tag|image-tags) ;;
  *)
    echo "::error::step must be check-inputs, require-zot, next-tag, or image-tags, not '${STEP:-}'"
    exit 1
    ;;
esac
