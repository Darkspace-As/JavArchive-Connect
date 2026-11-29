import json
import pytest
import sqlalchemy as sa

from javconnect.collections import CollectionService, parse_collection
from javconnect.sdk import Record, StoragePolicy, CollectionSnapshot
from javconnect.storage import records, personal, collection_items, migrate
from test_storage import store


def fixture():
    return CollectionSnapshot("Museum examples", (
        Record("fixture", "ONE", "Synthetic museum"),
        Record("fixture", "TWO", "Synthetic botanical archive"),
    ))


def test_preview_selection_and_idempotence(store):
    svc = CollectionService(store.engine, "owner-a")
    assert svc.import_snapshot(fixture(), selected=[1])["saved"] is False
    assert svc.lists() == []
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 0
    result = svc.import_snapshot(fixture(), selected=[1], policy=StoragePolicy.SAVE)
    cid = result["collection_id"]
    assert [r["external_id"] for r in svc.items(cid)] == ["TWO"]
    assert svc.import_snapshot(fixture(), selected=[1, 1], policy=StoragePolicy.SAVE)["collection_id"] == cid
    assert svc.lists()[0]["count"] == 1
    assert store.guest_page() == []
    uid = svc.items(cid)[0]["id"]
    svc.favorite(uid)
    svc.set_status(uid, "completed")
    assert svc.library()[0]["favorite"] is True
    assert svc.library()[0]["status"] == "completed"
    assert svc.remove(cid, uid)
    assert svc.items(cid) == []
    assert len(svc.library()) == 1
    assert svc.remove(cid, uid) is False


def test_private_scope_and_atomic_conflict(store):
    a = CollectionService(store.engine, "a")
    b = CollectionService(store.engine, "b")
    cid = a.import_snapshot(fixture(), selected=[0], policy=StoragePolicy.SAVE)["collection_id"]
    uid = a.items(cid)[0]["id"]
    assert b.items(cid) == [] and b.library() == [] and b.lists() == []
    assert not b.remove(cid, uid)
    with pytest.raises(ValueError):
        b.favorite(uid)
    with pytest.raises(ValueError):
        b.set_status(uid, "completed")
    with pytest.raises(ValueError):
        b.import_snapshot(CollectionSnapshot("rollback", (fixture().records[1], fixture().records[0])),
                          policy=StoragePolicy.SAVE)
    assert b.lists() == []
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 1


def test_public_record_reused_notes_preserved(store):
    store.save((Record("fixture", "ONE", "Original public title"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    svc = CollectionService(store.engine, "a")
    cid = svc.import_snapshot(fixture(), selected=[0], policy=StoragePolicy.SAVE)["collection_id"]
    uid = svc.items(cid)[0]["id"]
    with store.engine.begin() as conn:
        conn.execute(personal.update().where(personal.c.owner == "a").values(note="manual note"))
    svc.import_snapshot(fixture(), selected=[0], policy=StoragePolicy.SAVE)
    migrate(store.engine)
    assert svc.items(cid)[0]["title"] == "Original public title"
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(personal.c.note)) == "manual note"
    assert "favorite" not in store.guest_page()[0]
    assert "note" not in store.guest_page()[0]
    other = CollectionService(store.engine, "b")
    other.favorite(uid)
    assert other.library()[0]["favorite"] is True
    assert svc.library()[0]["favorite"] is False


def test_follows_and_invalid_selection(store):
    svc = CollectionService(store.engine, "a")
    svc.follow("fixture", "institution", "Museum")
    svc.follow("fixture", "institution", "Museum again")
    assert svc.follows() == [{"source": "fixture", "external_id": "institution", "label": "Museum"}]
    assert CollectionService(store.engine, "b").follows() == []
    svc.follow("fixture", "institution", "Museum", enabled=False)
    assert svc.follows() == []
    for selected in ([-1], [2], [True], "0"):
        with pytest.raises(ValueError):
            svc.import_snapshot(fixture(), selected=selected)
    with pytest.raises(ValueError):
        svc.import_snapshot(fixture(), selected=[], policy=StoragePolicy.SAVE)


def test_strict_import():
    row = {"source": "fixture", "external_id": "ONE", "title": "Synthetic museum"}
    assert len(parse_collection(json.dumps({"name": "A", "records": [row, row]}).encode()).records) == 1
    for obj in ({"name": "A", "records": [{**row, "token": "fake"}]},
                {"name": "A", "records": [row, {**row, "title": "Different"}]},
                {"name": "A", "records": [row]*501}):
        with pytest.raises(ValueError):
            parse_collection(json.dumps(obj).encode())
    with pytest.raises(ValueError):
        parse_collection(b'{"name":"A","name":"B","records":[]}')
    with pytest.raises(ValueError):
        parse_collection(b"x"*(1024*1024+1))
