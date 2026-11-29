import pytest

from javconnect.collections import CollectionService
from javconnect.exporting import select_records, render
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy
from test_storage import store


def test_collection_add_rename_and_owner_scope(store):
    a = CollectionService(store.engine, "owner-a")
    b = CollectionService(store.engine, "owner-b")
    source = a.import_snapshot(CollectionSnapshot("Original", (
        Record("fixture", "A", "Synthetic museum record"),)), policy=StoragePolicy.SAVE)["collection_id"]
    uid = a.items(source)[0]["id"]
    target = a.create("Second")
    a.add(target, uid)
    a.add(target, uid)
    a.rename(target, "Renamed")
    assert a.items(target) == a.items(source)
    assert {r["name"] for r in a.lists()} == {"Original", "Renamed"}
    with pytest.raises(ValueError):
        a.rename(target, "Original")
    with pytest.raises(ValueError):
        b.rename(target, "Other")
    with pytest.raises(ValueError):
        b.add(b.create("Other"), uid)
    assert a.remove(target, uid)
    assert len(a.library()) == 1


def test_library_filters_and_export_selection(store):
    a = CollectionService(store.engine, "owner-a")
    b = CollectionService(store.engine, "owner-b")
    a.import_snapshot(CollectionSnapshot("Examples", (
        Record("fixture", "A", "A_100% museum"),
        Record("fixture", "B", "Botanical archive"),
        Record("fixture", "C", "Catalog entry"),
    )), policy=StoragePolicy.SAVE)
    b.import_snapshot(CollectionSnapshot("Other", (
        Record("fixture", "D", "A_100% private"),)), policy=StoragePolicy.SAVE)
    rows = a.library()
    uid = rows[0]["id"]
    a.favorite(uid)
    a.set_status(uid, "completed")
    assert len(a.library(query="%")) == 1
    assert a.library(favorite_only=True) == a.library(status="completed")
    assert a.library(limit=1, offset=1) == rows[1:2]
    assert select_records(store.engine, "owner-a", ids=[uid])[0]["id"] == uid
    with pytest.raises(ValueError):
        select_records(store.engine, "owner-a", ids=[b.library()[0]["id"]])
    with pytest.raises(ValueError):
        a.library(limit=0)


def test_bad_pdf_font_is_reported(tmp_path):
    row = dict(title="Museum", source="fixture", external_id="A")
    bad = tmp_path / "not-a-font.ttf"
    bad.write_bytes(b"not a font")
    with pytest.raises(ValueError):
        render([row], "pdf", template="compact", font_path=bad)
