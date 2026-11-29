import json
import subprocess
import sys

import pytest

from javconnect.compact_exchange import parse_compact, MAX_COMPACT
from javconnect.exporting import render


def test_compact_exchange():
    row = {"source": "fixture", "external_id": "M-1", "title": "博物馆", "note": "private"}
    result = parse_compact(render([row], "json", template="compact"))
    assert result.records[0].title == "博物馆"
    for data in (
        b'{"schema_version":true,"records":[]}',
        b'{"schema_version":1,"schema_version":1,"records":[]}',
        b'{"schema_version":1,"records":[]}',
        b'{"schema_version":1,"records":[{"source":"fixture","external_id":"A","title":"Museum","note":"private"}]}',
        b'{"schema_version":1,"records":[{"source":"fixture","external_id":"A","title":"Museum"},{"source":"fixture","external_id":"A","title":"Other"}]}',
        b"x" * (MAX_COMPACT + 1),
    ):
        with pytest.raises(ValueError):
            parse_compact(data)


def test_native_import_preview_and_private_save(tmp_path, monkeypatch):
    db = tmp_path / "private.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    data = tmp_path / "compact.json"
    data.write_text('{"schema_version":1,"records":[{"external_id":"M-1","source":"fixture","title":"博物馆"}]}', encoding="utf-8")
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args], capture_output=True, text=True)
    assert run("compact-import", "--file", str(data)).returncode == 0
    assert not db.exists()
    assert run("compact-import", "--file", str(data), "--save", "--guest-visible").returncode != 0
    assert not db.exists()
    assert run("migrate").returncode == 0
    saved = run("compact-import", "--file", str(data), "--save")
    assert saved.returncode == 0, saved.stderr
    rows = json.loads(run("library").stdout)
    assert [row["external_id"] for row in rows] == ["M-1"]
    from javconnect.storage import Store
    import sqlalchemy as sa
    engine = sa.create_engine(f"sqlite:///{db}")
    try:
        assert Store(engine).guest_page() == []
    finally:
        engine.dispose()
