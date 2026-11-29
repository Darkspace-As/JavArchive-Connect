import pytest
import sqlalchemy as sa

from javconnect.collections import CollectionService
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy, SearchQuery
from javconnect.storage import records, personal, sync_changes, migrate
from javconnect.sync import SyncService
from javconnect.search import SearchService
from javconnect.cache import DemoCache
from test_storage import store


def snap(title, id_="ONE"):
    return CollectionSnapshot("Museum examples", (Record("fixture", id_, title),))


def setup(store):
    c = CollectionService(store.engine, "owner")
    cid = c.import_snapshot(snap("Original museum title"), policy=StoragePolicy.SAVE)["collection_id"]
    return c, c.items(cid)[0]["id"]


def test_stage_preview_accept_and_history(store):
    c, uid = setup(store)
    svc = SyncService(store.engine, "owner", clock=lambda: 100)
    preview = svc.compare(snap("Updated museum title"))
    assert not preview["staged"] and preview["changes"][0]["status"] == "proposed"
    assert svc.history() == []
    with store.engine.begin() as conn:
        conn.execute(personal.update().where(personal.c.record_id == uid).values(note="handwritten"))
    first = svc.compare(snap("Updated museum title"), stage=True)["changes"][0]
    assert first["status"] == "pending"
    assert svc.compare(snap("Updated museum title"), stage=True)["changes"][0]["id"] == first["id"]
    assert len(svc.history()) == 1 and c.library()[0]["title"] == "Original museum title"
    assert svc.resolve(first["id"], "accept") == "accepted"
    assert c.library()[0]["title"] == "Updated museum title"
    assert svc.compare(snap("Updated museum title"))["changes"] == []
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(personal.c.note)) == "handwritten"
    assert store.guest_page() == []
    migrate(store.engine)
    assert svc.history()[0]["status"] == "accepted"


def test_locked_and_stale_change(store):
    c, uid = setup(store)
    svc = SyncService(store.engine, "owner")
    change = svc.compare(snap("Remote title"), stage=True)["changes"][0]
    svc.edit_title(uid, "Manual title")
    assert svc.resolve(change["id"], "accept") == "stale"
    locked = svc.compare(snap("Remote title"), stage=True)["changes"][0]
    assert locked["title_locked"] and locked["status"] == "locked"
    assert len(svc.history()) == 1
    svc.unlock_title(uid)
    fresh = svc.compare(snap("Remote title"), stage=True)["changes"][0]
    assert fresh["id"] != change["id"]
    assert svc.resolve(fresh["id"], "ignore") == "ignored"
    assert c.library()[0]["title"] == "Manual title"
    assert svc.compare(snap("Remote title"), stage=True)["changes"][0]["status"] == "ignored"
    with pytest.raises(ValueError):
        svc.resolve(fresh["id"], "accept")


def test_scope_and_conflicting_proposals(store):
    c, uid = setup(store)
    svc = SyncService(store.engine, "owner")
    other = SyncService(store.engine, "other")
    a = svc.compare(snap("Title A"), stage=True)["changes"][0]
    b = svc.compare(snap("Title B"), stage=True)["changes"][0]
    assert other.compare(snap("Title C"), stage=True)["changes"][0]["status"] == "unavailable"
    assert other.history() == []
    with pytest.raises(ValueError):
        other.resolve(a["id"], "accept")
    with pytest.raises(ValueError):
        other.edit_title(uid, "Other title")
    assert svc.resolve(a["id"], "accept") == "accepted"
    assert svc.resolve(b["id"], "accept") == "stale"
    store.save((Record("fixture", "PUBLIC", "Public original"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    assert svc.compare(snap("New", "PUBLIC"), stage=True)["changes"][0]["status"] == "unavailable"
    assert store.guest_page()[0]["title"] == "Public original"


def test_cache_expiration_eviction_and_guest_freshness(store):
    now = [0]
    cache = DemoCache(ttl=2, capacity=2, clock=lambda: now[0])
    item = Record("fixture", "A", "Synthetic")
    cache.put("a", (item,))
    cache.put("b", ())
    assert cache.get("a") == (item,)
    cache.put("c", ())
    assert cache.get("b") is None
    now[0] = 2
    assert cache.get("a") is None
    with pytest.raises(ValueError):
        cache.put("private", (Record("other", "A", "Private"),))
    svc = SearchService(store, demo=True, cache=cache)
    assert svc.search(SearchQuery(scope="all"))["total"] == 3
    store.save((Record("fixture", "DEMO-001", "Synthetic museum"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    rows = svc.search(SearchQuery(scope="all"))["records"]
    assert len(rows) == 3 and rows[0]["origin"] == "local"
    cache.clear()
    assert cache.get("") is None
