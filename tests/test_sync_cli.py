import json
import subprocess
import sys


def test_sync_cli(tmp_path, monkeypatch):
    db = tmp_path / "catalog.sqlite"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{db}")
    path = tmp_path / "input.json"

    def write(title):
        path.write_text(json.dumps({"name": "Examples", "records": [
            {"source": "fixture", "external_id": "ONE", "title": title}]}))

    def run(*args):
        return subprocess.check_output([sys.executable, "-m", "javconnect", *args], text=True)

    write("Original")
    assert subprocess.run([sys.executable, "-m", "javconnect", "sync-preview", "--file", str(path)],
                          capture_output=True).returncode != 0
    assert not db.exists()
    run("migrate")
    run("collection-import", "--file", str(path), "--save")
    write("Revised")
    assert json.loads(run("sync-preview", "--file", str(path)))["changes"][0]["status"] == "proposed"
    assert json.loads(run("sync-history")) == []
    cid = json.loads(run("sync-stage", "--file", str(path), "--save"))["changes"][0]["id"]
    assert json.loads(run("sync-resolve", "--change-id", cid, "--decision", "accept", "--save"))["status"] == "accepted"
    assert json.loads(run("library"))[0]["title"] == "Revised"
