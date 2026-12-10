#!/usr/bin/env bash
# Runs lint.sh on small throwaway repos. Needs alembic, psycopg2 and a throwaway Postgres, which it
# empties, at DATABASE_URI (postgresql+psycopg2://..., as in the backends).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@test GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@test
failed=0

new_repo() { # a repo whose origin is itself, so origin's main stays where the fixture left it
  cd "$(mktemp -d)"
  git init --quiet --initial-branch=main
  git remote add origin "$PWD"
}
commit() { git add -A && git commit --quiet -m "$1"; }

expect() { # expect <pass|fail> <what the output must contain> <case>
  local result=pass out
  commit "$3"
  out=$(bash "$here/lint.sh" main 2>&1) || result=fail
  if [ $result = "$1" ] && grep -q "$2" <<<"$out"; then
    echo "ok    $3"
  else
    echo "WRONG $3 ($result):"
    echo "$out"
    failed=1
  fi
  git reset --quiet --hard main
}

prisma() { mkdir -p "prisma/migrations/$1" && cat > "prisma/migrations/$1/migration.sql"; }
new_repo
prisma 1_old <<<'DROP TABLE "AlreadyOnMain";'
commit main
git checkout --quiet -b pr
touch README.md
expect pass "No new migrations" "prisma: no new migration"
prisma 2_new <<<'ALTER TABLE "Room" ADD COLUMN "topic" TEXT, ADD COLUMN "hidden" BOOLEAN NOT NULL DEFAULT false;'
expect pass "Found 0 issues" "prisma: new columns"
prisma 2_new <<<'ALTER TABLE "Room" DROP COLUMN "topic";'
expect fail "ban-drop-column" "prisma: dropped column"
prisma 2_new <<<'-- no replacement; ignored since chat 1.0.70
-- squawk-ignore ban-drop-column
ALTER TABLE "Room" DROP COLUMN "topic";'
expect pass "Found 0 issues" "prisma: dropped column with the exception from DEPLOYS.md"

alembic_migration() { # alembic_migration <revision> <parent>, then the body of upgrade()
  { printf 'import sqlalchemy as sa\nfrom alembic import op\nrevision = "%s"\ndown_revision = %s\ndef upgrade():\n' "$1" "$2"
    sed 's/^/    /'; } > "alembic/versions/$1.py"
}
empty_database() {
  python -c 'import os, sqlalchemy as sa
with sa.create_engine(os.environ["DATABASE_URI"]).begin() as connection:
    connection.execute(sa.text("DROP SCHEMA public CASCADE; CREATE SCHEMA public"))'
}
empty_database
new_repo
mkdir -p alembic/versions
printf '[alembic]\nscript_location = alembic\n' > alembic.ini
cat > alembic/env.py <<'EOF'
import os
from alembic import context
from sqlalchemy import create_engine
with create_engine(os.environ["DATABASE_URI"]).connect() as connection:
    context.configure(connection=connection)
    with context.begin_transaction():
        context.run_migrations()
EOF
alembic_migration a None <<'EOF'
op.create_table("users", sa.Column("id", sa.Integer, primary_key=True), sa.Column("old", sa.Text), sa.Column("flag", sa.Text))
op.drop_column("users", "old")
EOF
commit main
git checkout --quiet -b pr
alembic_migration b '"a"' <<'EOF'
count = op.get_bind().execute(sa.text("SELECT count(*) FROM users WHERE flag LIKE :flag"), {"flag": "50%"}).scalar()
print(count, "users")
op.add_column("users", sa.Column("bio", sa.Text))
EOF
expect pass "Found 0 issues" "alembic: new column, in a migration that reads the database"
empty_database
alembic_migration b '"a"' <<'EOF'
op.execute("""
    -- no replacement; ignored since marketplace 1.0.136
    -- squawk-ignore ban-drop-column
    ALTER TABLE users DROP COLUMN flag
""")
EOF
alembic_migration c '"b"' <<'EOF'
op.add_column("users", sa.Column("flag", sa.Text))
op.drop_column("users", "flag")
EOF
expect fail "Found 1 issue " "alembic: one dropped column with the exception, one without"

exit $failed
