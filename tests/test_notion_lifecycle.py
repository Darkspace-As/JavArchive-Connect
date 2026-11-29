import json
import time
from uuid import uuid4

import pytest

from javconnect.accounts import AccountService, GrantUnavailable
from javconnect.notion_sync import refresh_grant, list_pages, find_delivery, plan
from javconnect.sdk import AccountGrant
from test_storage import store


def sample():
    bot, workspace = str(uuid4()), str(uuid4())
    return AccountGrant("notion", bot, int(time.time()) + 1000,
        json.dumps({"access_token": "old-access", "refresh_token": "old-refresh",
                    "workspace_id": workspace}).encode()), workspace


def test_refresh_and_vault_rotation(store):
    old, workspace = sample()
    service = AccountService(store.engine, b"x" * 32)
    uid = service.connect("owner", old)
    def transport(method, path, auth, payload):
        assert method == "POST" and path == "/v1/oauth/token" and auth.startswith("Basic ")
        assert payload == {"grant_type": "refresh_token", "refresh_token": "old-refresh"}
        return {"access_token": "new-access", "refresh_token": "new-refresh",
                "bot_id": old.subject, "workspace_id": workspace}
    def renew(grant):
        return refresh_grant(grant, str(uuid4()), "fixture", transport=transport)
    assert service.renew("owner", uid, renew) == uid
    assert json.loads(service.grant("owner", uid).access_token)["refresh_token"] == "new-refresh"
    with pytest.raises(GrantUnavailable):
        service.renew("other", uid, renew)
    with pytest.raises(ValueError):
        service.renew("owner", uid, lambda g: AccountGrant("notion", str(uuid4()), g.expires_at, b"x"))
    assert json.loads(service.grant("owner", uid).access_token)["access_token"] == "new-access"
    assert service.disconnect("owner", uid)
    with pytest.raises(GrantUnavailable):
        service.renew("owner", uid, renew)


def test_authorized_pages_and_pagination():
    grant, _ = sample()
    uid = str(uuid4())
    def transport(method, path, auth, payload):
        assert (method, path, auth) == ("POST", "/v1/search", "Bearer old-access")
        assert payload["query"] == "Notes" and payload["start_cursor"] == "cursor"
        assert payload["filter"] == {"property": "object", "value": "page"}
        return {"results": [{"object": "page", "id": uid, "properties": {
                    "title": {"type": "title", "title": [{"plain_text": "Notes"}]}}},
                    {"object": "page", "id": str(uuid4()), "in_trash": True},
                    {"object": "data_source", "id": str(uuid4())}],
                "has_more": True, "next_cursor": "next"}
    assert list_pages(grant, "Notes", "cursor", transport=transport) == {
        "pages": [{"id": uid, "title": "Notes"}], "next_cursor": "next"}


def test_delivery_reconciliation_is_read_only():
    grant, _ = sample()
    payload = plan([{"title": "Museum", "source": "fixture", "external_id": "A", "status": "planned"}], str(uuid4()))
    calls = []
    def transport(method, path, auth):
        calls.append(method)
        return {"results": [], "has_more": False}
    assert find_delivery(grant, payload, transport=transport) == {"status": "not_found"}
    assert calls == ["GET"]
