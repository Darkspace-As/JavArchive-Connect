import json
import sqlite3
import subprocess
import sys
from contextlib import closing

import pytest
import sqlalchemy as sa

from javconnect.maintenance import backup_sqlite, verify_backup, restore_backup
from javconnect.storage import Store, migrate
from javconnect.sdk import Record, StoragePolicy


def test_backup_round_trip(tmp_path):
    original = tmp_path / "original.sqlite"
    backup = tmp_path / "backup.sqlite"
    restored = tmp_path / "restored.sqlite"
    engine = sa.create_engine(f"sqlite:///{original}")
    store = Store(engine)
    try:
        migrate(engine)
        store.save((Record("fixture", "A", "Museum example"),),
                   policy=StoragePolicy.SAVE, guest_visible=True)
        backup_sqlite(engine, backup)
        report = verify_backup(backup)
        assert report["valid"] and report["integrity_ok"] and report["foreign_keys_ok"]
        store.save((Record("fixture", "B", "New museum example"),),
                   policy=StoragePolicy.SAVE, guest_visible=True)
        restore_backup(backup, restored)
        assert verify_backup(restored)["valid"]
        with closing(sqlite3.connect(restored)) as db:
            assert db.execute("SELECT title FROM records").fetchall() == [("Museum example",)]
        assert len(store.guest_page()) == 2
        assert restored.stat().st_mode & 0o077 == 0
        with pytest.raises(FileExistsError):
            restore_backup(backup, original)
        with pytest.raises(FileExistsError):
            restore_backup(backup, restored)
    finally:
        engine.dispose()


def test_invalid_or_missing_backup(tmp_path):
    missing = tmp_path / "missing.sqlite"
    with pytest.raises(ValueError):
        verify_backup(missing)
    assert not missing.exists()
    unrelated = tmp_path / "unrelated.sqlite"
    with closing(sqlite3.connect(unrelated)) as db:
        db.execute("CREATE TABLE unrelated (id INTEGER)")
        db.commit()
    assert not verify_backup(unrelated)["valid"]
    dest = tmp_path / "dest.sqlite"
    with pytest.raises(ValueError):
        restore_backup(unrelated, dest)
    assert not dest.exists()
    bad = tmp_path / "bad.sqlite"
    bad.write_bytes(b"not SQLite")
    with pytest.raises(sqlite3.DatabaseError):
        verify_backup(bad)


def test_cli_no_active_database_access(tmp_path, monkeypatch):
    active = tmp_path / "absent.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{active}")
    source = tmp_path / "source.sqlite"
    engine = sa.create_engine(f"sqlite:///{source}")
    try:
        migrate(engine)
    finally:
        engine.dispose()
    output = tmp_path / "restore.sqlite"
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args],
                              capture_output=True, text=True, timeout=20)
    assert json.loads(run("backup-verify", "--file", str(source)).stdout)["valid"]
    assert run("backup-restore", "--file", str(source), "--output", str(output)).returncode != 0
    assert not output.exists()
    result = run("backup-restore", "--file", str(source), "--output", str(output), "--write")
    assert result.returncode == 0, result.stderr
    assert verify_backup(output)["valid"]
    assert not active.exists()
