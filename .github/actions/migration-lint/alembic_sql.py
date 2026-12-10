"""Runs the new alembic migrations on the job's throwaway database and writes the SQL they sent to a file.

Usage: python alembic_sql.py <output.sql> <new migration file>...

They really run, because `alembic upgrade --sql` fails on a migration that reads the database first.
"""
import os
import sys

from alembic import command
from alembic.config import Config
from alembic.script import ScriptDirectory
from alembic.util import to_tuple
from sqlalchemy import event
from sqlalchemy.engine import Engine

output, *files = sys.argv[1:]
files = {os.path.realpath(file) for file in files}
config = Config("alembic.ini")
new = [r for r in ScriptDirectory.from_config(config).walk_revisions() if os.path.realpath(r.path) in files]

# First the database as the base branch leaves it, unrecorded
parents = {parent for revision in new for parent in to_tuple(revision.down_revision, default=())}
for parent in parents - {revision.revision for revision in new}:
    command.upgrade(config, parent)

with open(output, "w", encoding="utf-8") as sql:

    @event.listens_for(Engine, "before_cursor_execute")
    def record(conn, cursor, statement, parameters, context, executemany):
        if not executemany:  # only bulk inserts, which no rule looks at
            sql.write(cursor.mogrify(statement, parameters).decode().rstrip().rstrip(";") + ";\n")

    command.upgrade(config, "head")
