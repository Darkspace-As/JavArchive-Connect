"""Offline database diagnostics and explicit SQLite backup."""
import os
import sqlite3
import tempfile
from contextlib import closing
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
    """Create a consistent backup without retaining encrypted provider grants."""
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
        with closing(sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True, timeout=5)) as src:
            with closing(sqlite3.connect(name, timeout=5)) as target:
                src.backup(target, pages=128)
                tables = {row[0] for row in target.execute(
                    "SELECT name FROM sqlite_master WHERE type='table'")}
                if "account_credentials" in tables:
                    # Keep account identities for accurate disconnected status, but never
                    # publish provider ciphertext, nonce, or expiry with a database backup.
                    target.execute("DELETE FROM account_credentials")
                    target.commit()
                    target.execute("VACUUM")
                if target.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                    raise ValueError("Backup integrity check failed")
        with open(name, "rb") as stream:
            os.fsync(stream.fileno())
        os.link(name, dest)
    finally:
        os.unlink(name)



def verify_backup(path):
    """Read an offline backup without creating it or executing a migration."""
    path = Path(path)
    if path.is_symlink() or not path.is_file():
        raise ValueError("Existing regular backup file required")
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=5)) as db:
        db.execute("PRAGMA query_only=ON")
        db.execute("PRAGMA trusted_schema=OFF")
        integrity = db.execute("PRAGMA integrity_check(1)").fetchone() == ("ok",)
        foreign_keys_ok = db.execute("PRAGMA foreign_key_check").fetchone() is None
        tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        revisions = []
        if "alembic_version" in tables:
            revisions = [r[0] for r in db.execute("SELECT version_num FROM alembic_version ORDER BY version_num")]
        missing = sorted(set(metadata.tables) - tables)
        missing_columns = {}
        for name, table in metadata.tables.items():
            if name in tables:
                actual = {r[1] for r in db.execute(f'PRAGMA table_info("{name}")')}
                absent = sorted(set(table.c.keys()) - actual)
                if absent:
                    missing_columns[name] = absent
    cfg = Config()
    cfg.set_main_option("script_location", str(Path(__file__).parent / "migrations"))
    expected = sorted(ScriptDirectory.from_config(cfg).get_heads())
    return {"integrity_ok": integrity, "foreign_keys_ok": foreign_keys_ok,
            "revision": revisions, "expected_revision": expected, "missing_tables": missing,
            "missing_columns": missing_columns,
            "valid": integrity and foreign_keys_ok and revisions == expected and not missing and not missing_columns}


def restore_backup(source, destination):
    """Restore only to a new file. Never replace the active catalog."""
    source, destination = Path(source), Path(destination)
    if not verify_backup(source)["valid"]:
        raise ValueError("Backup is not a valid catalog")
    engine = sa.create_engine(sa.URL.create("sqlite", database=str(source)))
    try:
        backup_sqlite(engine, destination)
    finally:
        engine.dispose()
