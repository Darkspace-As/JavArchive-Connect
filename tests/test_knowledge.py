import csv
import io
import json
import os

import pytest

from javconnect.knowledge import deliver
from javconnect.exporting import select_records
from javconnect.collections import CollectionService
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy
from test_storage import store


def rows_for(store):
    ctl = CollectionService(store.engine, "local")
    ctl.import_snapshot(CollectionSnapshot("Museum", (
        Record("fixture", "A", "Synthetic museum"),
        Record("fixture", "B", "Synthetic library"),
    )), policy=StoragePolicy.SAVE)
    ctl.set_note(ctl.library()[0]["id"], "PRIVATE HANDWRITTEN")
    return select_records(store.engine, "local", all_records=True)


def test_obsidian_preview_repeat_and_conflicts(store, tmp_path):
    rows = rows_for(store)
    tmp_path = tmp_path / "output"
    tmp_path.mkdir()
    preview = deliver(rows, "obsidian", tmp_path)
    assert preview["counts"]["new"] == 2
    assert not list(tmp_path.iterdir())
    first = deliver(rows, "obsidian", tmp_path, write=True)
    assert first["counts"]["created"] == 2
    files = sorted(tmp_path.glob("*.md"))
    assert len(files) == 2
    assert all("PRIVATE HANDWRITTEN" not in p.read_text() for p in files)
    if hasattr(os, "O_NOFOLLOW"):
        assert deliver(rows, "obsidian", tmp_path, write=True)["counts"]["unchanged"] == 2
    files[0].write_text("User note", encoding="utf-8")
    result = deliver(rows, "obsidian", tmp_path, write=True)
    assert result["counts"]["conflict"] >= 1
    assert files[0].read_text() == "User note"
    assert len(list(tmp_path.iterdir())) == 2


def test_notion_csv_and_idempotence(store, tmp_path):
    rows = rows_for(store)
    tmp_path = tmp_path / "output"
    tmp_path.mkdir()
    assert deliver(rows, "notion", tmp_path)["counts"]["new"] == 1
    assert not list(tmp_path.iterdir())
    result = deliver(rows, "notion", tmp_path, write=True)
    path = tmp_path / result["files"][0]["file"]
    records = list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8-sig"))))
    assert len(records) == 2
    assert {r["external_id"] for r in records} == {"A", "B"}
    assert "note" not in records[0]
    if hasattr(os, "O_NOFOLLOW"):
        assert deliver(rows, "notion", tmp_path, write=True)["counts"]["unchanged"] == 1
    assert len(list(tmp_path.iterdir())) == 1


def test_existing_link_and_missing_directory(store, tmp_path):
    rows = rows_for(store)
    tmp_path = tmp_path / "output"
    tmp_path.mkdir()
    planned = deliver(rows, "obsidian", tmp_path)["files"][0]["file"]
    outside = tmp_path / "untouched.txt"
    outside.write_text("preserve")
    (tmp_path / planned).symlink_to(outside)
    result = deliver(rows, "obsidian", tmp_path, write=True)
    assert result["counts"]["conflict"] == 1
    assert outside.read_text() == "preserve"
    assert (tmp_path / planned).is_symlink()
    with pytest.raises(ValueError):
        deliver(rows, "obsidian", tmp_path / "missing", write=True)
    assert not (tmp_path / "missing").exists()



def test_conflict_copy_preserves_original_and_is_repeatable(store, tmp_path):
    rows = rows_for(store)
    dest = tmp_path / "notes"
    dest.mkdir()
    first = deliver(rows, "obsidian", dest, write=True)
    original = dest / first["files"][0]["file"]
    original.write_text("User maintained note", encoding="utf-8")
    normal = deliver(rows, "obsidian", dest)
    assert normal["counts"]["conflict"] == 1
    preview = deliver(rows, "obsidian", dest, conflict_copy=True)
    assert preview["preserved_originals"] == 1
    copy = next(item for item in preview["files"] if "preserved_original" in item)
    revision = dest / copy["file"]
    assert not revision.exists()
    assert copy["preserved_original"] == original.name
    result = deliver(rows, "obsidian", dest, conflict_copy=True, write=True)
    assert result["counts"]["created"] == 1
    assert original.read_text() == "User maintained note"
    assert revision.is_file()
    again = deliver(rows, "obsidian", dest, conflict_copy=True, write=True)
    assert again["counts"]["unchanged"] == 2
    assert len(list(dest.iterdir())) == 3
    revision.write_text("Another user note", encoding="utf-8")
    result = deliver(rows, "obsidian", dest, conflict_copy=True, write=True)
    assert result["counts"]["conflict"] == 1
    assert revision.read_text() == "Another user note"
    assert original.read_text() == "User maintained note"
    with pytest.raises(ValueError):
        deliver(rows, "notion", dest, conflict_copy=True)
