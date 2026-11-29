import json

import pytest
import sqlalchemy as sa

from javconnect.host_bridge import HostBridge, handle
from javconnect.host_client import HostClient, HostUnavailable, LocalTransport, MAX_RESPONSE
from javconnect.sdk import Record, StoragePolicy
from javconnect.storage import Store, migrate
from test_storage import store


def test_public_client_paging_and_details(store):
    store.save((Record("fixture", "A", "Museum A"), Record("fixture", "B", "Museum B")),
               policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("fixture", "C", "Private museum"),), policy=StoragePolicy.SAVE)
    bridge = HostBridge(store)
    def transport(raw):
        response = handle(raw, bridge)
        return json.dumps(response).encode(), int("error" in response)
    client = HostClient(transport)
    assert client.manifest()["capabilities"]["private_read"] is False
    first = client.search("Museum", limit=1)
    assert first["total"] == 2 and first["next_offset"] == 1
    second = client.search("Museum", limit=1, offset=first["next_offset"])
    assert second["next_offset"] is None and not second["has_more"]
    assert client.detail("fixture", "A") == first["records"][0]
    assert client.detail("fixture", "C") is None
    assert client.search(offset=100)["records"] == []


@pytest.mark.parametrize("body,code", [
    (b"invalid json", 0),
    (b'{"id":1,"id":2,"version":1,"result":{}}', 0),
    (b'{"id":true,"version":1,"result":{}}', 0),
    (b'{"id":1,"version":true,"result":{}}', 0),
    (b'{"id":1,"version":1,"result":{}}', 1),
    (b'{"id":1,"version":1,"error":"arbitrary secret"}', 1),
    (b"x" * (MAX_RESPONSE + 1), 0),
])
def test_invalid_response(body, code):
    client = HostClient(lambda raw: (body, code))
    with pytest.raises(HostUnavailable, match="invalid_response"):
        client.manifest()


def test_unsafe_projection_rejected():
    row = {"id": "d9f9a2ba-4a13-454f-a7bd-744958d4267a", "source": "fixture",
           "external_id": "A", "title": "Museum", "note": "private"}
    def transport(raw):
        return json.dumps({"id": 1, "version": 1, "result": {"record": row}}).encode(), 0
    client = HostClient(transport)
    with pytest.raises(HostUnavailable, match="invalid_response"):
        client.detail("fixture", "A")
    del row["note"]
    with pytest.raises(HostUnavailable, match="invalid_response"):
        client.detail("fixture", "B")


def test_local_transport(tmp_path):
    path = tmp_path / "catalog.sqlite"
    client = HostClient(LocalTransport(path))
    with pytest.raises(HostUnavailable, match="catalog_unavailable"):
        client.search()
    assert not path.exists()
    engine = sa.create_engine(f"sqlite:///{path}")
    try:
        store = Store(engine)
        migrate(engine)
        store.save((Record("fixture", "A", "Museum"),), policy=StoragePolicy.SAVE, guest_visible=True)
    finally:
        engine.dispose()
    before = path.read_bytes()
    assert client.manifest()["protocol_version"] == 1
    assert client.search()["total"] == 1
    assert client.detail("fixture", "A")["title"] == "Museum"
    assert path.read_bytes() == before
