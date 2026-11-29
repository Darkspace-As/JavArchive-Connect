import json
import time
from uuid import uuid4

import pytest

from javconnect.notion_sync import authorization_url, callback_code, exchange, plan, sync_pages
from javconnect.sdk import AccountGrant


def test_oauth_state_and_token_exchange():
    client, bot, workspace = (str(uuid4()) for _ in range(3))
    url = authorization_url(client, "expected")
    assert url.startswith("https://api.notion.com/v1/oauth/authorize?")
    assert "state=expected" in url
    assert callback_code("/notion/callback?code=fixture&state=expected", "expected") == "fixture"
    for path in ("/notion/callback?code=fixture&state=wrong", "/notion/callback?error=access_denied&state=expected",
                 "/notion/callback?code=a&code=b&state=expected", "/other?code=a&state=expected"):
        with pytest.raises(ValueError):
            callback_code(path, "expected")
    def transport(method, path, auth, payload):
        assert (method, path) == ("POST", "/v1/oauth/token")
        assert auth.startswith("Basic ")
        assert payload["code"] == "fixture"
        return {"access_token": "synthetic-access", "refresh_token": "synthetic-refresh",
                "bot_id": bot, "workspace_id": workspace}
    grant = exchange(client, "synthetic-secret", "fixture", transport=transport)
    assert grant.provider == "notion" and grant.subject == bot
    assert json.loads(grant.access_token)["workspace_id"] == workspace
    assert "synthetic-access" not in repr(grant)


def test_page_sync_preparation_and_duplicate_guard():
    parent, page_id, bot = (str(uuid4()) for _ in range(3))
    rows = [dict(title="Museum", source="fixture", external_id="A", status="planned",
                 id="internal", favorite=True, note="PRIVATE")]
    payload = plan(rows, parent)
    assert payload["parent"]["page_id"] == parent
    assert "PRIVATE" not in str(payload) and "internal" not in str(payload)
    grant = AccountGrant("notion", bot, int(time.time()) + 60,
                         b'{"access_token":"fixture","refresh_token":"fixture"}')
    calls = []
    def create(method, path, auth, data=None):
        assert auth == "Bearer fixture"
        calls.append(method)
        if method == "GET":
            return {"results": [], "has_more": False}
        assert path == "/v1/pages" and data == payload
        return {"id": page_id}
    assert sync_pages(grant, payload, transport=create) == {"status": "created", "page_id": page_id}
    assert calls == ["GET", "POST"]
    title = payload["properties"]["title"]["title"][0]["text"]["content"]
    def existing(method, path, auth):
        assert method == "GET"
        return {"results": [{"type": "child_page", "child_page": {"title": title}, "id": page_id}],
                "has_more": False}
    assert sync_pages(grant, payload, transport=existing)["status"] == "existing"
    with pytest.raises(ValueError):
        plan(rows * 51, parent)
    with pytest.raises(ValueError):
        sync_pages(AccountGrant("fixture", bot, int(time.time()) + 60, b"x"), payload, transport=create)
