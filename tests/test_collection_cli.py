import json
import subprocess
import sys


def test_collection_cli(tmp_path, monkeypatch):
    db = tmp_path / "catalog.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    path = tmp_path / "input.json"
    path.write_text(json.dumps({"name": "Examples", "records": [
        {"source": "fixture", "external_id": "ONE", "title": "Synthetic museum"},
        {"source": "fixture", "external_id": "TWO", "title": "Synthetic library"}]}))

    def run(*args):
        return subprocess.check_output([sys.executable, "-m", "javconnect", *args], text=True)

    assert json.loads(run("collection-import", "--file", str(path)))["saved"] is False
    assert not db.exists()
    run("migrate")
    result = json.loads(run("collection-import", "--file", str(path), "--save", "--select", "1"))
    items = json.loads(run("collection-items", "--collection-id", result["collection_id"]))
    assert [r["external_id"] for r in items] == ["TWO"]
    uid = items[0]["id"]
    run("favorite", "--record-id", uid)
    run("record-status", "--record-id", uid, "--status", "completed")
    assert json.loads(run("library"))[0]["status"] == "completed"
    run("collection-remove", "--collection-id", result["collection_id"], "--record-id", uid)
    assert json.loads(run("library"))[0]["favorite"] is True
