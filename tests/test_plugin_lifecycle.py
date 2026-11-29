import json
import subprocess
import sys

import pytest
import sqlalchemy as sa

from javconnect.plugin_lifecycle import PluginConfig, ManagedPlugin, parse_config, save_config, load_config
from javconnect.host_client import HostUnavailable
from javconnect.storage import Store, migrate
from javconnect.sdk import Record, StoragePolicy


def test_disabled_does_not_create_client():
    def forbidden(*args):
        pytest.fail("Disabled plugin must not start a client")
    plugin = ManagedPlugin(client_factory=forbidden)
    assert plugin.status() == {"status": "disabled", "enabled": False}
    with pytest.raises(HostUnavailable, match="plugin_disabled"):
        plugin.search()
    with pytest.raises(HostUnavailable, match="plugin_disabled"):
        plugin.detail("fixture", "A")


def test_config_strict_roundtrip(tmp_path):
    config = PluginConfig(enabled=True, timeout=3, page_size=10)
    path = tmp_path / "plugin.json"
    save_config(config, path)
    assert load_config(path) == config
    with pytest.raises(FileExistsError):
        save_config(PluginConfig(), path)
    assert load_config(path) == config
    for obj in (dict(config.as_dict(), enabled=1), dict(config.as_dict(), timeout=0),
                dict(config.as_dict(), protocol_version=True), dict(config.as_dict(), schema_version=2),
                dict(config.as_dict(), catalog="/tmp/catalog"), dict(config.as_dict(), page_size=101)):
        with pytest.raises(ValueError):
            parse_config(json.dumps(obj).encode())
    with pytest.raises(ValueError):
        parse_config(b'{"enabled":true,"enabled":false}')
    with pytest.raises(ValueError):
        parse_config(b" " * 4097)
    link = tmp_path / "link.json"
    link.symlink_to(path)
    with pytest.raises(ValueError):
        load_config(link)


def test_lifecycle_real_subprocess(tmp_path):
    catalog = tmp_path / "catalog.sqlite"
    config = PluginConfig(enabled=True, page_size=1)
    plugin = ManagedPlugin(config, catalog=catalog)
    assert plugin.status()["status"] == "unavailable"
    assert not catalog.exists()
    engine = sa.create_engine(f"sqlite:///{catalog}")
    try:
        store = Store(engine)
        migrate(engine)
        store.save((Record("fixture", "A", "Museum A"), Record("fixture", "B", "Museum B")),
                   policy=StoragePolicy.SAVE, guest_visible=True)
        store.save((Record("fixture", "C", "Private museum"),), policy=StoragePolicy.SAVE)
    finally:
        engine.dispose()
    before = catalog.read_bytes()
    assert plugin.status()["status"] == "ready"
    assert plugin.search()["next_offset"] == 1
    assert plugin.search(offset=1)["records"][0]["external_id"] == "B"
    assert plugin.detail("fixture", "C") is None
    assert catalog.read_bytes() == before
    disabled = ManagedPlugin(PluginConfig(), catalog=catalog)
    assert disabled.status()["status"] == "disabled"


def test_cli_config_and_status(tmp_path):
    path = tmp_path / "plugin.json"
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect.plugin_lifecycle", *args],
                              capture_output=True, text=True, timeout=20)
    assert json.loads(run("status").stdout)["status"] == "disabled"
    assert not json.loads(run("config", "--enable").stdout)["written"]
    assert run("config", "--enable", "--output", str(path)).returncode != 0
    assert not path.exists()
    assert run("config", "--enable", "--output", str(path), "--write").returncode == 0
    assert load_config(path).enabled
    result = run("status", "--config", str(path))
    assert result.returncode == 1
    assert json.loads(result.stdout)["reason"] == "catalog_unavailable"
    assert run("config", "--disable", "--output", str(path), "--write").returncode != 0
    assert load_config(path).enabled



def test_incompatible_handshake_prevents_queries(tmp_path):
    class FakeClient:
        def __init__(self, transport):
            pass
        def manifest(self):
            raise HostUnavailable("incompatible_plugin")
        def search(self, *args, **kwargs):
            pytest.fail("Incompatible plugin must not be queried")
    plugin = ManagedPlugin(PluginConfig(enabled=True), catalog=tmp_path / "fixture.sqlite",
                           client_factory=FakeClient)
    assert plugin.status() == {"status": "unavailable", "enabled": True,
                               "reason": "incompatible_plugin"}
    with pytest.raises(HostUnavailable, match="incompatible_plugin"):
        plugin.search()
