import json
import sqlite3
import subprocess
import sys
from contextlib import closing

import pytest
import sqlalchemy as sa

from javconnect.maintenance import doctor, backup_sqlite
from javconnect.sdk import Record, StoragePolicy
from javconnect.storage import Store, migrate
from test_storage import store


def test_doctor_on_current_schema(store):
    report = doctor(store.engine)
    assert report["ready"]
    assert report["revision"] == report["expected_revision"]
    assert not report["missing_tables"]
    assert not report["missing_columns"]
    assert "url" not in report


def test_backup_consistency_no_overwrite(tmp_path):
    source = tmp_path / "catalog.sqlite"
    dest = tmp_path / "copy.sqlite"
    engine = sa.create_engine(f"sqlite:///{source}")
    store = Store(engine)
    try:
        assert not doctor(engine)["ready"]
        migrate(engine)
        store.save((Record("fixture", "A", "Synthetic museum"),),
                   policy=StoragePolicy.SAVE, guest_visible=True)
        backup_sqlite(engine, dest)
        with closing(sqlite3.connect(dest)) as db:
            assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
            assert db.execute("SELECT title FROM records").fetchall() == [("Synthetic museum",)]
        assert dest.stat().st_mode & 0o077 == 0
        before = dest.read_bytes()
        with pytest.raises(FileExistsError):
            backup_sqlite(engine, dest)
        assert before == dest.read_bytes()
        assert not list(tmp_path.glob(".javconnect-backup-*"))
    finally:
        engine.dispose()


def test_cli_requires_migration_and_backup_consent(tmp_path, monkeypatch):
    source = tmp_path / "catalog.sqlite"
    output = tmp_path / "backup.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{source}")
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args],
                              capture_output=True, text=True, timeout=20)
    assert run("doctor").returncode != 0
    assert run("collection-create", "--name", "Examples").returncode != 0
    assert not source.exists()
    with closing(sqlite3.connect(source)) as db:
        db.execute("CREATE TABLE old_example (id INTEGER)")
        db.commit()
    report = run("doctor")
    assert report.returncode == 1
    assert not json.loads(report.stdout)["ready"]
    assert run("backup", "--output", str(output)).returncode != 0
    assert not output.exists()
    assert run("backup", "--output", str(output), "--write").returncode == 0
    assert run("migrate").returncode == 0
    assert json.loads(run("doctor").stdout)["ready"]
    assert run("backup", "--output", str(output), "--write").returncode != 0
