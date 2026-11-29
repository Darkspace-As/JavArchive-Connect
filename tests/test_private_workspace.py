import json
import time
import os
from contextlib import contextmanager
from http.server import HTTPServer
from threading import Thread
from urllib.request import Request, urlopen
from urllib.error import HTTPError

import pytest

from javconnect.private_web import Workspace, PrivateHandler
from javconnect.collections import CollectionService
from javconnect.sdk import Record, CollectionSnapshot, StoragePolicy
from javconnect.web import ASSETS
from test_storage import store


@contextmanager
def private_server(workspace):
    with HTTPServer(("127.0.0.1", 0), PrivateHandler) as server:
        server.workspace = workspace
        server.token = "fixture-session-token"
        server.deadline = time.monotonic() + 60
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}", server
        finally:
            server.shutdown()
            thread.join(timeout=5)


def seed(store):
    lib = CollectionService(store.engine, "local-operator")
    lib.import_snapshot(CollectionSnapshot("Museum", (Record("fixture", "A", "Museum example"),)),
                        policy=StoragePolicy.SAVE)
    CollectionService(store.engine, "another-owner").import_snapshot(
        CollectionSnapshot("Other", (Record("fixture", "B", "Private other owner"),)),
        policy=StoragePolicy.SAVE)
    return lib.library()[0]["id"]


def test_private_workspace_security_and_management(store):
    uid = seed(store)
    workspace = Workspace(store.engine)
    with private_server(workspace) as (base, server):
        def request(action, params=None, *, auth=True, origin=base):
            headers = {"Content-Type": "application/json", "Origin": origin}
            if auth:
                headers["Authorization"] = "Bearer " + server.token
            raw = json.dumps({"action": action, "params": params or {}}).encode()
            with urlopen(Request(base + "/api", data=raw, headers=headers), timeout=5) as response:
                assert response.headers["Cache-Control"] == "no-store"
                return json.load(response)["result"]
        with pytest.raises(HTTPError) as err:
            request("settings", auth=False)
        assert err.value.code == 401
        with pytest.raises(HTTPError) as err:
            request("settings", origin="https://example.org")
        assert err.value.code == 403
        assert request("settings")["vault_configured"] is False
        params = {"query": "", "favorite_only": False, "status": None, "offset": 0}
        assert [row["id"] for row in request("library", params)["records"]] == [uid]
        assert request("favorite", {"id": uid, "enabled": True})["ok"]
        assert request("library", params)["records"][0]["favorite"]
        assert request("note-save", {"id": uid, "note": "private note", "expected": ""})["ok"]
        with pytest.raises(HTTPError):
            request("note-save", {"id": uid, "note": "stale", "expected": ""})
        assert request("note", {"id": uid})["note"] == "private note"
        cid = request("collection-create", {"name": "Local list"})["id"]
        request("collection-add", {"collection_id": cid, "id": uid})
        assert request("items", {"collection_id": cid})[0]["id"] == uid
        request("collection-remove", {"collection_id": cid, "id": uid})
        assert request("items", {"collection_id": cid}) == []
        result = request("export", {"ids": [uid], "format": "md", "template": "reference"})
        assert result["filename"] == "catalog.md" and "private note" not in result["text"]
        with pytest.raises(HTTPError):
            request("notion-sync", {"ids": [uid], "account_id": "fixture", "parent_id": "fixture", "confirmed": False})
        server.deadline = time.monotonic() - 1
        with pytest.raises(HTTPError) as err:
            request("settings")
        assert err.value.code == 401


def test_pwa_static_only():
    manifest = json.loads(ASSETS["/manifest.webmanifest"][1])
    assert manifest["display"] == "standalone" and manifest["start_url"] == "/"
    worker = ASSETS["/sw.js"][1].decode()
    assert "cache.add('/offline.html')" in worker
    assert "url.pathname!=='/'" in worker
    assert "/api" not in worker and "/search" not in worker
    assert b"serviceWorker.register" in ASSETS["/app.js"][1]


@pytest.mark.skipif(os.getenv("JAVCONNECT_BROWSER_TEST") != "1", reason="Browser job only")
@pytest.mark.parametrize("engine", ["chromium", "webkit"])
def test_private_browser_unlock_lock(store, engine):
    from playwright.sync_api import sync_playwright, expect
    seed(store)
    with private_server(Workspace(store.engine)) as (base, server), sync_playwright() as p:
        browser = getattr(p, engine).launch()
        try:
            page = browser.new_page(viewport={"width": 390, "height": 844})
            page.goto(base)
            expect(page.locator("#unlock")).to_be_visible()
            expect(page.locator("#workspace")).not_to_be_visible()
            page.locator("#token").fill(server.token)
            page.locator("#login button").click()
            expect(page.locator("#rows article")).to_have_count(1)
            expect(page.locator("#rows")).to_contain_text("Museum example")
            page.locator("#rows").get_by_role("button", name="收藏", exact=True).click()
            expect(page.locator("#rows").get_by_role("button", name="取消收藏")).to_be_visible()
            page.locator('[data-tab="settings"]').click()
            expect(page.locator("#info")).to_contain_text("未配置")
            page.locator("#lock").click()
            expect(page.locator("#unlock")).to_be_visible()
            expect(page.locator("#rows article")).to_have_count(0)
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
            server.deadline = time.monotonic() + 4
            page.locator("#token").fill(server.token)
            page.locator("#login button").click()
            expect(page.locator("#workspace")).to_be_visible()
            expect(page.locator("#unlock")).to_be_visible(timeout=8000)
            expect(page.locator("#rows article")).to_have_count(0)
        finally:
            browser.close()



def test_notion_preview_ticket_binds_payload(store, monkeypatch):
    from uuid import uuid4
    from javconnect.accounts import AccountService
    from javconnect.sdk import AccountGrant
    from javconnect.notion_ledger import payload_digest
    from javconnect.notion_sync import plan
    from javconnect.exporting import select_records
    uid = seed(store)
    service = AccountService(store.engine, b"x" * 32)
    aid = service.connect("local-operator", AccountGrant(
        "notion", str(uuid4()), int(time.time()) + 3600,
        b'{"access_token":"fixture","refresh_token":"fixture"}'))
    workspace = Workspace(store.engine, service)
    parent = str(uuid4())
    params = {"account_id": aid, "ids": [uid], "parent_id": parent, "confirmed": False}
    writes = []
    def send(service, account_id, ids, parent_id, *, expected_digest):
        assert expected_digest == payload_digest(plan(select_records(store.engine, "local-operator", ids=ids), parent_id))
        writes.append(account_id)
        return {"status": "created", "id": "fixture-receipt"}
    monkeypatch.setattr(workspace.ledger, "send", send)
    with pytest.raises(ValueError):
        workspace.call("notion-sync", dict(params, confirmed=True, ticket="missing"))
    first = workspace.call("notion-preview", params)
    CollectionService(store.engine, "local-operator").set_status(uid, "completed")
    with pytest.raises(ValueError):
        workspace.call("notion-sync", dict(params, confirmed=True, ticket=first["ticket"]))
    assert not writes
    second = workspace.call("notion-preview", params)
    assert workspace.call("notion-sync", dict(params, confirmed=True, ticket=second["ticket"]))["status"] == "created"
    with pytest.raises(ValueError):
        workspace.call("notion-sync", dict(params, confirmed=True, ticket=second["ticket"]))
    third = workspace.call("notion-preview", params)
    ticket, binding, _ = workspace.preview
    workspace.preview = (ticket, binding, time.monotonic() - 1)
    with pytest.raises(ValueError):
        workspace.call("notion-sync", dict(params, confirmed=True, ticket=third["ticket"]))
    assert writes == [aid]


def test_ledger_digest_mismatch_never_claims_or_sends(store):
    from uuid import uuid4
    from javconnect.accounts import AccountService
    from javconnect.sdk import AccountGrant
    uid = seed(store)
    service = AccountService(store.engine, b"x" * 32)
    aid = service.connect("local-operator", AccountGrant(
        "notion", str(uuid4()), int(time.time()) + 3600, b"fixture"))
    workspace = Workspace(store.engine, service)
    def forbidden(*args):
        pytest.fail("Changed payload cannot be sent")
    with pytest.raises(ValueError, match="changed since preview"):
        workspace.ledger.send(service, aid, [uid], str(uuid4()),
                              expected_digest="invalid", sender=forbidden)
    assert workspace.ledger.history() == []
