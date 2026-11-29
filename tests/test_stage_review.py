import json
import subprocess
import sys

import pytest
import sqlalchemy as sa

from javconnect.accounts import AccountService
from javconnect.collections import CollectionService, parse_collection
from javconnect.sdk import AccountGrant, Record, SearchQuery, StoragePolicy
from javconnect.storage import credentials
from test_storage import store


@pytest.mark.parametrize("bad", ["a\x00b", "a\ud800b"])
def test_invalid_metadata(bad):
    with pytest.raises(ValueError):
        Record("fixture", "A", bad)
    with pytest.raises(ValueError):
        SearchQuery(bad)
    with pytest.raises(ValueError):
        parse_collection(json.dumps({"name": "Example", "records": [
            {"source": "fixture", "external_id": "A", "title": bad}]}).encode())


def test_note_isolation_and_guest_projection(store):
    store.save((Record("fixture", "public", "Public museum example"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    uid = store.guest_page()[0]["id"]
    a = CollectionService(store.engine, "first")
    b = CollectionService(store.engine, "second")
    a.set_note(uid, "Private note")
    assert a.note(uid) == "Private note"
    assert b.note(uid) == ""
    b.set_note(uid, "Other note")
    assert a.note(uid) == "Private note"
    assert b.note(uid) == "Other note"
    assert "note" not in store.guest_page()[0]
    with pytest.raises(ValueError):
        a.set_note(uid, "a" * 10001)
    with pytest.raises(ValueError):
        a.note("missing")


def test_account_status_is_not_false_positive(store):
    a = AccountService(store.engine, b"a"*32, clock=lambda: 100)
    uid = a.connect("owner", AccountGrant("fixture", "sample", 200, b"synthetic"))
    wrong = AccountService(store.engine, b"b"*32, clock=lambda: 100)
    assert a.list("owner")[0]["status"] == "stored"
    assert wrong.list("owner")[0]["status"] == "unavailable"
    with store.engine.begin() as conn:
        conn.execute(credentials.update().where(credentials.c.account_id == uid).values(expires_at=201))
    row = a.list("owner")[0]
    assert row["status"] == "unavailable"
    assert set(row) == {"id", "provider", "subject", "expires_at", "status"}


def test_read_commands_do_not_create_catalog(tmp_path, monkeypatch):
    db = tmp_path / "absent.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    for args in [("library",), ("collections",), ("follows",), ("note", "--record-id", "missing"),
                 ("serve",), ("sync-history",), ("export", "--all-records")]:
        result = subprocess.run([sys.executable, "-m", "javconnect", *args],
                                capture_output=True, timeout=10)
        assert result.returncode != 0
        assert not db.exists()


def test_guest_catalog_import_is_explicit(tmp_path, monkeypatch):
    db = tmp_path / "catalog.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    payload = tmp_path / "museum.json"
    payload.write_text(json.dumps({"name": "Public museum", "records": [
        {"source": "fixture", "external_id": "A", "title": "Museum catalog"}]}))
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args],
                              capture_output=True, text=True)
    assert json.loads(run("catalog-import", "--file", str(payload)).stdout)["saved"] is False
    assert not db.exists()
    assert run("catalog-import", "--file", str(payload), "--save").returncode != 0
    assert not db.exists()
    assert run("migrate").returncode == 0
    assert run("catalog-import", "--file", str(payload), "--save", "--guest-visible").returncode == 0
    from javconnect.storage import Store
    engine = sa.create_engine(f"sqlite:///{db}")
    try:
        assert Store(engine).guest_page()[0]["title"] == "Museum catalog"
    finally:
        engine.dispose()
