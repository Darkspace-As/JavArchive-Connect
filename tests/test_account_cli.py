import json
import subprocess
import sys


def test_demo_cli(tmp_path, monkeypatch):
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", f"sqlite:///{tmp_path / 'cli.sqlite'}")
    monkeypatch.setenv("JAVCONNECT_VAULT_KEY_FILE", str(tmp_path / "vault.key"))

    def run(*args):
        return subprocess.check_output([sys.executable, "-m", "javconnect", *args], text=True)

    run("migrate")
    run("account-key-init")
    a = json.loads(run("account-demo", "--demo-subject", "one"))
    b = json.loads(run("account-demo", "--demo-subject", "two"))
    assert a["id"] != b["id"] and a["synthetic"] is True
    data = json.loads(run("accounts"))
    assert len(data) == 2
    assert all("ciphertext" not in row and "access_token" not in row for row in data)
    run("account-disconnect", "--account-id", a["id"])
    assert next(row for row in json.loads(run("accounts")) if row["id"] == a["id"])["status"] == "disconnected"
