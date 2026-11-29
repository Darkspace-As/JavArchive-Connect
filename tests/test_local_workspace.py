import json

import pytest

from javconnect.desktop import DesktopController
from javconnect.collections import CollectionService
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy
from javconnect.sync import SyncService
from javconnect.local_tasks import run_snapshot
from test_storage import store


def snapshot(path, title):
    path.write_text(json.dumps({"name": "Museum", "records": [
        {"source": "fixture", "external_id": "A", "title": title}]}), encoding="utf-8")


def test_desktop_controller_preview_and_private_notes(store, tmp_path):
    ctl = DesktopController(store.engine, "a")
    path = tmp_path / "catalog.json"
    snapshot(path, "Synthetic museum")
    assert not ctl.import_file(path)["saved"]
    assert ctl.library.library() == []
    assert ctl.import_file(path, save=True)["saved"]
    uid = ctl.library.library()[0]["id"]
    ctl.library.set_note(uid, "first", expected="")
    with pytest.raises(ValueError):
        ctl.library.set_note(uid, "overwrite", expected="")
    assert ctl.library.note(uid) == "first"
    assert store.guest_page() == []
    assert CollectionService(store.engine, "b").library() == []
    data = ctl.export_bytes([uid], "json", "detailed")
    assert json.loads(data)["records"][0]["id"] == uid
    assert b"first" not in data
    with pytest.raises(ValueError):
        DesktopController(store.engine, "b").export_bytes([uid], "md", "compact")


def test_sync_receipts_and_retry(store, tmp_path):
    ctl = DesktopController(store.engine, "a")
    path = tmp_path / "catalog.json"
    snapshot(path, "Original")
    ctl.import_file(path, save=True)
    snapshot(path, "Updated")
    receipts = tmp_path / "runs"
    receipts.mkdir(mode=0o700)
    preview = ctl.sync(path)
    assert len(preview["changes"]) == 1
    assert list(receipts.iterdir()) == []
    assert SyncService(store.engine, "a").history() == []
    snapshot(path, "Changed after preview")
    with pytest.raises(ValueError):
        ctl.sync(path, stage=True, receipt_dir=receipts, expected_digest=preview["sha256"])
    assert list(receipts.iterdir()) == []
    preview = ctl.sync(path)
    result = ctl.sync(path, stage=True, receipt_dir=receipts, expected_digest=preview["sha256"])
    again = ctl.sync(path, stage=True, receipt_dir=receipts)
    assert result["run_id"] != again["run_id"]
    assert len(SyncService(store.engine, "a").history()) == 1
    assert ctl.library.library()[0]["title"] == "Original"
    logs = list(receipts.glob("*.json"))
    assert len(logs) == 4
    assert all(p.stat().st_mode & 0o077 == 0 for p in logs)
    assert all("Changed after preview" not in p.read_text() for p in logs)


def test_sync_failed_receipt(store, tmp_path, monkeypatch):
    path = tmp_path / "catalog.json"
    snapshot(path, "Example")
    root = tmp_path / "runs"
    root.mkdir(mode=0o700)
    def fail(*args, **kwargs):
        raise ValueError("synthetic failure")
    monkeypatch.setattr(SyncService, "compare", fail)
    with pytest.raises(ValueError):
        run_snapshot(store.engine, "a", path, stage=True, receipt_dir=root)
    result = json.loads(next(root.glob("*-result.json")).read_text())
    assert result["status"] == "failed"
    assert "synthetic failure" not in str(result)
