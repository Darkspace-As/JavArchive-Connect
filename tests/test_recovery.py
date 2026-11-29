import json
import os
import sqlite3
import subprocess
import sys
from uuid import uuid4
from contextlib import closing

import pytest
import sqlalchemy as sa

from javconnect.maintenance import backup_sqlite, verify_backup, restore_backup
from javconnect.collections import CollectionService
from javconnect.storage import Store, migrate, accounts, credentials
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy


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


def test_backup_excludes_provider_credential_rows_and_restore_requires_reauthorization(tmp_path):
    original = tmp_path / "original.sqlite"
    backup = tmp_path / "backup.sqlite"
    restored = tmp_path / "restored.sqlite"
    engine = sa.create_engine(f"sqlite:///{original}")
    store = Store(engine)
    account_id = str(uuid4())
    # Opaque random fixture bytes only; this test does not use a provider token.
    nonce = os.urandom(12)
    ciphertext = os.urandom(64)
    try:
        migrate(engine)
        private = CollectionService(engine, "local")
        collection_id = private.import_snapshot(
            CollectionSnapshot("Private list", (Record("fixture", "A", "Private catalog example"),)),
            policy=StoragePolicy.SAVE)["collection_id"]
        uid = private.items(collection_id)[0]["id"]
        private.favorite(uid)
        private.set_status(uid, "completed")
        private.set_note(uid, "Private note")
        with engine.begin() as conn:
            conn.execute(accounts.insert().values(
                id=account_id, owner="local", provider="fixture", subject="synthetic-subject"))
            conn.execute(credentials.insert().values(
                account_id=account_id, nonce=nonce, ciphertext=ciphertext, expires_at=2_000_000_000))

        backup_sqlite(engine, backup)
        assert verify_backup(backup)["valid"]
        backup_bytes = backup.read_bytes()
        assert ciphertext not in backup_bytes
        assert nonce not in backup_bytes
        with closing(sqlite3.connect(backup)) as db:
            assert db.execute("SELECT count(*) FROM account_credentials").fetchone() == (0,)
            assert db.execute("SELECT count(*) FROM external_accounts").fetchone() == (1,)
            assert db.execute("SELECT title FROM records").fetchone() == ("Private catalog example",)
        with engine.connect() as conn:
            assert conn.scalar(sa.select(sa.func.count()).select_from(credentials)) == 1

        restore_backup(backup, restored)
        assert verify_backup(restored)["valid"]
        with closing(sqlite3.connect(restored)) as db:
            assert db.execute("SELECT count(*) FROM account_credentials").fetchone() == (0,)
        assert ciphertext not in restored.read_bytes()
        restored_engine = sa.create_engine(f"sqlite:///{restored}")
        try:
            from javconnect.accounts import AccountService, GrantUnavailable
            restored_private = CollectionService(restored_engine, "local")
            assert restored_private.library()[0]["favorite"] is True
            assert restored_private.library()[0]["status"] == "completed"
            assert restored_private.note(uid) == "Private note"
            assert restored_private.lists()[0]["name"] == "Private list"
            assert restored_private.items(collection_id)[0]["id"] == uid
            service = AccountService(restored_engine, os.urandom(32), clock=lambda: 100)
            assert service.list("local")[0]["status"] == "disconnected"
            with pytest.raises(GrantUnavailable):
                service.grant("local", account_id)
        finally:
            restored_engine.dispose()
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
