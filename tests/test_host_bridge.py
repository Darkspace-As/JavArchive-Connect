import io
import json
import subprocess
import sys

import pytest
import sqlalchemy as sa

from javconnect.host_bridge import HostBridge, handle, serve_once, MAX_REQUEST
from javconnect.storage import Store, migrate
from javconnect.sdk import Record, StoragePolicy
from javconnect import __version__
from test_storage import store


def req(method, params=None, version=1):
    return json.dumps({"id": 1, "version": version, "method": method,
                       "params": params or {}}).encode()


def test_guest_bridge_projection_and_isolation(store):
    store.save((Record("fixture", "A", "Public museum"),), policy=StoragePolicy.SAVE,
               guest_visible=True)
    store.save((Record("fixture", "B", "Private library"),), policy=StoragePolicy.SAVE)
    bridge = HostBridge(store)
    response = handle(req("catalog.search"), bridge)
    assert response["result"]["total"] == 1
    assert set(response["result"]["records"][0]) == {"id", "source", "external_id", "title"}
    assert handle(req("catalog.detail", {"source": "fixture", "external_id": "B"}), bridge)["result"]["record"] is None
    assert handle(req("catalog.search", {"scope": "demo"}), bridge)["error"] == "invalid_request"
    assert handle(req("catalog.search", {"owner": "local-operator"}), bridge)["error"] == "invalid_request"
    assert handle(req("catalog.search", {"limit": True}), bridge)["error"] == "invalid_request"
    assert handle(req("catalog.write"), bridge)["error"] == "invalid_request"


def test_protocol_limits_and_version():
    assert handle(req("manifest"))["result"]["plugin_version"] == __version__
    assert handle(req("manifest", version=2))["error"] == "unsupported_version"
    assert handle(req("manifest", version=True))["error"] == "unsupported_version"
    assert handle(b'{"id":1,"id":2,"version":1,"method":"manifest","params":{}}')["error"] == "invalid_request"
    assert handle(b" " * (MAX_REQUEST + 1))["error"] == "invalid_request"
    assert handle(b"\xff")["error"] == "invalid_request"
    assert handle(req("catalog.search"))["error"] == "catalog_unavailable"
    output = io.StringIO()
    assert serve_once(io.BytesIO(req("manifest") + b"\n"), output) == 0
    assert json.loads(output.getvalue())["result"]["capabilities"]["write"] is False


def test_subprocess_manifest_and_read_only_catalog(tmp_path):
    path = tmp_path / "catalog.sqlite"
    def run(method, params=None, catalog=None):
        args = [sys.executable, "-m", "javconnect.host_bridge"]
        if catalog is not None:
            args += ["--catalog", str(catalog)]
        return subprocess.run(args, input=req(method, params) + b"\n",
                              capture_output=True, timeout=20)
    assert json.loads(run("manifest").stdout)["result"]["protocol_version"] == 1
    assert run("catalog.search", catalog=path).returncode != 0
    assert not path.exists()
    engine = sa.create_engine(f"sqlite:///{path}")
    try:
        store = Store(engine)
        migrate(engine)
        store.save((Record("fixture", "A", "Museum example"),),
                   policy=StoragePolicy.SAVE, guest_visible=True)
    finally:
        engine.dispose()
    before = path.read_bytes()
    response = run("catalog.search", catalog=path)
    assert response.returncode == 0, response.stderr
    assert json.loads(response.stdout)["result"]["total"] == 1
    assert path.read_bytes() == before
