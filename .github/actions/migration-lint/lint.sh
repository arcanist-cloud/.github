#!/usr/bin/env bash
# Run from the backend's checkout. Usage: lint.sh <base branch>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${RUNNER_TEMP:-$(mktemp -d)}

# New = not on the base branch yet. On main itself that's nothing.
git fetch --quiet --depth=1 origin "$1"
added=$(git diff --name-only --no-renames --diff-filter=A FETCH_HEAD HEAD -- \
  'prisma/migrations/*/migration.sql' 'alembic/versions/*.py')
if [ -z "$added" ]; then
  echo "No new migrations."
  exit 0
fi
mapfile -t files <<<"$added"
printf 'New migration: %s\n' "${files[@]}"

squawk=$work/squawk
curl -sSfL --retry 3 -o "$squawk" https://github.com/sbdchd/squawk/releases/download/v2.75.0/squawk-linux-x64
echo "def514307e277cb4cd3a9de2c5c7b8eb1b600d02466afe45266b55737a2d6cc0  $squawk" | sha256sum --check --quiet
chmod +x "$squawk"

if [ -f alembic.ini ]; then
  python "$here/alembic_sql.py" "$work/new-migrations.sql" "${files[@]}"
  files=("$work/new-migrations.sql")
fi

if ! "$squawk" --config "$here/squawk.toml" "${files[@]}"; then
  echo "::error::This migration can break the version that's still running. Find the safe steps, or how to write down an exception, in https://github.com/arcanist-cloud/.github/blob/main/DEPLOYS.md"
  exit 1
fi
