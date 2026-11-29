"""Offline database diagnostics and explicit SQLite backup."""
import os
import sqlite3
import tempfile
from pathlib import Path

import sqlalchemy as sa
from alembic.migration import MigrationContext
from alembic.script import ScriptDirectory
from alembic.config import Config

from javconnect.storage import metadata


def doctor(engine):
    """Report schema readiness without migrating or exposing connection strings."""
    cfg = Config()
    cfg.set_main_option("script_location", str(Path(__file__).parent / "migrations"))
    expected = set(ScriptDirectory.from_config(cfg).get_heads())
    with engine.connect() as conn:
        inspector = sa.inspect(conn)
        missing = sorted(set(metadata.tables) - set(inspector.get_table_names()))
        current = set(MigrationContext.configure(conn).get_current_heads())
        missing_columns = {}
        for name, table in metadata.tables.items():
            if name not in missing:
                absent = sorted(set(table.c.keys()) - {c["name"] for c in inspector.get_columns(name)})
                if absent:
                    missing_columns[name] = absent
        return {"backend": engine.dialect.name, "revision": sorted(current),
                "expected_revision": sorted(expected), "missing_tables": missing,
                "missing_columns": missing_columns,
                "ready": current == expected and not missing and not missing_columns}


def backup_sqlite(engine, destination):
    """Use SQLite's consistent online backup API, not a raw copy of a live DB."""
    if engine.dialect.name != "sqlite" or not engine.url.database:
        raise ValueError("SQLite file database required")
    source = Path(engine.url.database)
    dest = Path(destination)
    if not source.is_file() or source.is_symlink() or not dest.parent.is_dir() or dest.suffix != ".sqlite":
        raise ValueError("Existing SQLite file and destination directory required")
    if dest.exists() or dest.is_symlink():
        raise FileExistsError("Backup destination already exists")
    fd, name = tempfile.mkstemp(prefix=".javconnect-backup-", dir=dest.parent)
    os.close(fd)
    try:
        with sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True, timeout=5) as src:
            with sqlite3.connect(name, timeout=5) as target:
                try:
                    src.backup(target, pages=128)
                    if target.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                        raise ValueError("Backup integrity check failed")
                finally:
                    target.close()
            src.close()
        with open(name, "rb") as stream:
            os.fsync(stream.fileno())
        os.link(name, dest)
    finally:
        os.unlink(name)
