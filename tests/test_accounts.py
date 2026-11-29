import pytest
import sqlalchemy as sa

from javconnect.accounts import AccountService, GrantUnavailable, key_file
from javconnect.collections import CollectionService
from javconnect.sdk import AccountGrant, Record, StoragePolicy, SearchQuery, CollectionSnapshot
from javconnect.storage import credentials, migrate
from javconnect.search import SearchService
from test_storage import store


def test_accounts_isolation_expiration_and_disconnect(store):
    now = [100]
    svc = AccountService(store.engine, b"k"*32, clock=lambda: now[0])
    private = CollectionService(store.engine, "owner-a")
    cid = private.import_snapshot(CollectionSnapshot(
        "Private examples", (Record("fixture", "P-1", "Private record"),)),
        policy=StoragePolicy.SAVE)["collection_id"]
    uid = private.items(cid)[0]["id"]
    private.favorite(uid)
    private.set_status(uid, "completed")
    private.set_note(uid, "Private note")
    a = svc.connect("owner-a", AccountGrant("fixture", "same", 200, b"synthetic-token-a"))
    b = svc.connect("owner-b", AccountGrant("fixture", "same", 200, b"synthetic-token-b"))
    assert a != b
    assert svc.grant("owner-a", a).access_token == b"synthetic-token-a"
    assert b"synthetic-token-a" not in repr(svc.grant("owner-a", a)).encode()
    with pytest.raises(GrantUnavailable):
        svc.grant("owner-b", a)
    assert svc.disconnect("owner-b", a) is False
    assert [row["id"] for row in svc.list("owner-a")] == [a]
    assert svc.connect("owner-a", AccountGrant("fixture", "same", 300, b"rotated-fixture")) == a
    assert svc.grant("owner-a", a).access_token == b"rotated-fixture"
    now[0] = 300
    assert svc.list("owner-a")[0]["status"] == "expired"
    with pytest.raises(GrantUnavailable):
        svc.grant("owner-a", a)
    assert svc.disconnect("owner-a", a)
    assert svc.list("owner-a")[0]["status"] == "disconnected"
    assert private.library()[0]["favorite"] is True
    assert private.library()[0]["status"] == "completed"
    assert private.note(uid) == "Private note"
    assert private.lists()[0]["name"] == "Private examples"
    assert private.items(cid)[0]["id"] == uid


def test_ciphertext_and_guest_independence(store):
    svc = AccountService(store.engine, b"a"*32, clock=lambda: 100)
    a = svc.connect("local", AccountGrant("fixture", "one", 200, b"synthetic-secret"))
    with store.engine.connect() as conn:
        row = conn.execute(sa.select(credentials)).mappings().one()
        assert b"synthetic-secret" not in row["ciphertext"]
    wrong = AccountService(store.engine, b"b"*32, clock=lambda: 100)
    with pytest.raises(GrantUnavailable):
        wrong.grant("local", a)
    with store.engine.begin() as conn:
        conn.execute(credentials.update().values(expires_at=201))
    with pytest.raises(GrantUnavailable):
        svc.grant("local", a)
    store.save((Record("fixture", "public", "Synthetic example"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    migrate(store.engine)
    rows = SearchService(store).search(SearchQuery())["records"]
    assert len(rows) == 1
    assert "subject" not in rows[0] and "ciphertext" not in rows[0]


def test_key_file(tmp_path):
    path = tmp_path / "vault.key"
    key = key_file(path, create=True)
    assert len(key) == 32 and key_file(path) == key
    with pytest.raises(FileExistsError):
        key_file(path, create=True)
    link = tmp_path / "link"
    link.symlink_to(path)
    with pytest.raises(OSError):
        key_file(link)
    path.chmod(0o644)
    with pytest.raises(ValueError):
        key_file(path)


def test_upgrade_existing_catalog(tmp_path):
    from pathlib import Path
    from alembic import command
    from alembic.config import Config
    from javconnect import storage

    engine = sa.create_engine(f"sqlite:///{tmp_path / 'old.sqlite'}")
    cfg = Config()
    cfg.set_main_option("script_location", str(Path(storage.__file__).parent / "migrations"))
    with engine.begin() as conn:
        cfg.attributes["connection"] = conn
        command.upgrade(cfg, "0001_catalog")
    old = storage.Store(engine)
    old.save((Record("fixture", "old", "Old synthetic catalog"),),
             policy=StoragePolicy.SAVE, guest_visible=True)
    migrate(engine)
    migrate(engine)
    assert old.guest_page()[0]["external_id"] == "old"
    assert AccountService(engine, b"k"*32).list("local") == []
    engine.dispose()
