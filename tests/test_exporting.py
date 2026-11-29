import csv
import io
import json
import subprocess
import sys

import pytest

from javconnect.collections import CollectionService
from javconnect.exporting import render, select_records, write_new
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy
from test_storage import store


def test_owner_selection(store):
    for owner, external_id in [("first", "A"), ("second", "B")]:
        service = CollectionService(store.engine, owner)
        service.import_snapshot(CollectionSnapshot("Example", (
            Record("fixture", external_id, "Museum record"),)), policy=StoragePolicy.SAVE)
    a = select_records(store.engine, "first", all_records=True)
    b = select_records(store.engine, "second", all_records=True)
    assert [r["external_id"] for r in a] == ["A"]
    assert select_records(store.engine, "first", ids=[a[0]["id"]]) == a
    with pytest.raises(ValueError):
        select_records(store.engine, "first", ids=[b[0]["id"]])
    assert store.guest_page() == []


def test_formats_and_escaping(tmp_path):
    row = dict(title="=1+1 <script> [[embed]]", source="fixture", external_id="A",
               id="example", favorite=False, status=None, note="secret")
    md = render([row], "md").decode()
    assert "<script>" not in md and "[[" not in md and "secret" not in md
    obj = json.loads(render([row], "json", template="compact"))
    assert obj["records"] == [{k: row[k] for k in ("title", "source", "external_id")}]
    csv_row = next(csv.DictReader(io.StringIO(render([row], "csv").decode("utf-8-sig"))))
    assert csv_row["title"].startswith("'=")
    assert render([row], "pdf").startswith(b"%PDF-")
    with pytest.raises(ValueError):
        render([dict(row, title="示例")], "pdf")
    assert "示例" in render([dict(row, title="示例")], "md").decode()
    dest = tmp_path / "notes.md"
    write_new(dest, b"first", "md")
    with pytest.raises(FileExistsError):
        write_new(dest, b"second", "md")
    assert dest.read_bytes() == b"first"
    assert list(tmp_path.iterdir()) == [dest]


def test_cli_explicit_export(tmp_path, monkeypatch):
    db = tmp_path / "catalog.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args],
                              capture_output=True, text=True)
    assert run("export", "--all-records").returncode != 0
    assert not db.exists()
    assert run("migrate").returncode == 0
    snapshot = tmp_path / "import.json"
    snapshot.write_text(json.dumps({"name": "Examples", "records": [
        {"source": "fixture", "external_id": "A", "title": "Museum record"}]}))
    assert run("collection-import", "--file", str(snapshot), "--save").returncode == 0
    out = tmp_path / "catalog.json"
    assert json.loads(run("export", "--all-records").stdout)["written"] is False
    assert not out.exists()
    assert run("export", "--all-records", "--format", "json", "--output", str(out)).returncode != 0
    assert not out.exists()
    result = run("export", "--all-records", "--format", "json", "--output", str(out), "--write")
    assert result.returncode == 0, result.stderr
    assert json.loads(out.read_text())["records"][0]["title"] == "Museum record"
    assert run("export", "--all-records", "--format", "json", "--output", str(out), "--write").returncode != 0
