"""Notion OAuth for a trusted local operator, plus explicit append-only page sync.
No passwords, cookies, arbitrary hosts, or automatic writes.
"""
import base64
import hashlib
import http.client
import json
import secrets
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlencode, urlsplit, parse_qs
from uuid import UUID

from javconnect.sdk import AccountGrant, valid_text
from javconnect.exporting import TEMPLATES

API_VERSION = "2026-03-11"
REDIRECT = "http://localhost:8766/notion/callback"
OWNER = "local-operator"
# Local vault validity window, not a claim about Notion token lifetime.
LOCAL_GRANT_SECONDS = 30 * 86400


def request(method, path, authorization, payload=None):
    if not path.startswith("/v1/") or "\r" in path or "\n" in path:
        raise ValueError("Invalid API path")
    conn = http.client.HTTPSConnection("api.notion.com", timeout=20)
    try:
        conn.request(method, path, body=None if payload is None else json.dumps(payload).encode(),
                     headers={"Authorization": authorization, "Notion-Version": API_VERSION,
                              "Content-Type": "application/json"})
        response = conn.getresponse()
        raw = response.read(2_000_001)
        if not 200 <= response.status < 300 or len(raw) > 2_000_000:
            raise ValueError(f"Notion request rejected ({response.status})")
        obj = json.loads(raw)
        if not isinstance(obj, dict):
            raise ValueError("Invalid Notion response")
        return obj
    except (OSError, http.client.HTTPException, UnicodeError, json.JSONDecodeError):
        raise ValueError("Notion request failed; check authorization and connection") from None
    finally:
        conn.close()


def authorization_url(client_id, state):
    return "https://api.notion.com/v1/oauth/authorize?" + urlencode({
        "client_id": str(UUID(client_id)), "redirect_uri": REDIRECT,
        "response_type": "code", "owner": "user", "state": state})


def callback_code(path, expected_state):
    url = urlsplit(path)
    if url.path != "/notion/callback" or url.scheme or url.netloc:
        raise ValueError("Invalid callback")
    query = parse_qs(url.query, max_num_fields=8)
    states, codes = query.get("state", []), query.get("code", [])
    if "error" in query or len(states) != 1 or len(codes) != 1:
        raise ValueError("Authorization denied or invalid callback")
    if not secrets.compare_digest(states[0].encode(), expected_state.encode()) or not 1 <= len(codes[0]) <= 4096:
        raise ValueError("Invalid authorization state")
    return codes[0]


def exchange(client_id, client_secret, code, *, transport=request):
    if not client_secret or len(client_secret) > 4096:
        raise ValueError("OAuth client secret required")
    basic = base64.b64encode((str(UUID(client_id)) + ":" + client_secret).encode()).decode()
    result = transport("POST", "/v1/oauth/token", "Basic " + basic,
                       {"grant_type": "authorization_code", "code": code, "redirect_uri": REDIRECT})
    return _grant_from_response(result)


def _grant_from_response(result):
    token, refresh = result.get("access_token"), result.get("refresh_token")
    if not valid_text(token, 4096) or not valid_text(refresh, 4096) or any(c in token or c in refresh for c in "\r\n"):
        raise ValueError("Notion did not return an authorized token pair")
    subject = str(UUID(result["bot_id"]))
    workspace = str(UUID(result["workspace_id"]))
    raw = json.dumps({"access_token": token, "refresh_token": refresh,
                      "workspace_id": workspace}).encode()
    return AccountGrant("notion", subject, int(time.time()) + LOCAL_GRANT_SECONDS, raw)


def refresh_grant(grant, client_id, client_secret, *, transport=request):
    if grant.provider != "notion" or grant.expires_at <= int(time.time()):
        raise ValueError("Active local Notion grant required; reauthorize")
    if not valid_text(client_secret, 4096):
        raise ValueError("OAuth client secret required")
    old = json.loads(grant.access_token)
    refresh = old.get("refresh_token")
    if not valid_text(refresh, 4096):
        raise ValueError("Refresh token unavailable; reauthorize")
    basic = base64.b64encode((str(UUID(client_id)) + ":" + client_secret).encode()).decode()
    response = transport("POST", "/v1/oauth/token", "Basic " + basic,
                         {"grant_type": "refresh_token", "refresh_token": refresh})
    updated = _grant_from_response(response)
    if updated.subject != grant.subject or json.loads(updated.access_token)["workspace_id"] != old["workspace_id"]:
        raise ValueError("Renewed authorization identity mismatch")
    return updated


def _bearer(grant):
    if grant.provider != "notion" or grant.expires_at <= int(time.time()):
        raise ValueError("Active Notion authorization required")
    token = json.loads(grant.access_token)["access_token"]
    if not valid_text(token, 4096) or "\r" in token or "\n" in token:
        raise ValueError("Invalid stored authorization")
    return "Bearer " + token


def list_pages(grant, query="", cursor=None, *, transport=request):
    """One bounded page of authorized page titles; no persistence."""
    if not valid_text(query, 200, allow_empty=True):
        raise ValueError("Invalid page query")
    body = {"page_size": 50, "filter": {"property": "object", "value": "page"}}
    if query:
        body["query"] = query
    if cursor is not None:
        if not valid_text(cursor, 200):
            raise ValueError("Invalid cursor")
        body["start_cursor"] = cursor
    result = transport("POST", "/v1/search", _bearer(grant), body)
    pages = []
    for item in result["results"]:
        if item.get("object") != "page" or item.get("in_trash") or item.get("archived") or item.get("is_archived"):
            continue
        title = []
        for prop in item.get("properties", {}).values():
            if prop.get("type") == "title":
                title = prop.get("title", [])
                break
        text = "".join(part.get("plain_text", "") for part in title)[:500]
        pages.append({"id": str(UUID(item["id"])), "title": text or "Untitled"})
    next_cursor = result.get("next_cursor") if result.get("has_more") else None
    if result.get("has_more") and not valid_text(next_cursor, 200):
        raise ValueError("Invalid page pagination")
    return {"pages": pages, "next_cursor": next_cursor}


def login(client_id, client_secret, *, browser=webbrowser.open):
    if not client_secret or len(client_secret) > 4096:
        raise ValueError("OAuth client secret required")
    state = secrets.token_urlsafe(32)
    url = authorization_url(client_id, state)
    result = []
    cancelled = []
    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass
        def setup(self):
            self.request.settimeout(5)
            super().setup()
        def do_GET(self):
            try:
                if self.headers.get("Host") != "localhost:8766":
                    raise ValueError("Invalid host")
                parsed = urlsplit(self.path)
                query = parse_qs(parsed.query, max_num_fields=8)
                if parsed.path == "/notion/callback" and "error" in query and len(query.get("state", [])) == 1 and secrets.compare_digest(query["state"][0].encode(), state.encode()):
                    cancelled.append(True)
                    raise ValueError("Authorization cancelled")
                code = callback_code(self.path, state)
                result.append(code)
                status, message = 200, b"Authorization received. Return to JavConnect."
            except ValueError:
                status, message = 400, b"Authorization not accepted. Return to JavConnect."
            self.send_response(status)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(message)))
            self.end_headers()
            self.wfile.write(message)
    with HTTPServer(("127.0.0.1", 8766), Callback) as server:
        server.timeout = 1
        if not browser(url):
            raise ValueError("Could not open system browser")
        deadline = time.monotonic() + 180
        while not result and not cancelled and time.monotonic() < deadline:
            server.handle_request()
    if not result:
        raise ValueError("Authorization not completed")
    return exchange(client_id, client_secret, result[0])


def plan(rows, parent_id, template="reference"):
    parent = str(UUID(parent_id))
    if template not in TEMPLATES or not 1 <= len(rows) <= 50:
        raise ValueError("Select 1–50 records for a Notion batch")
    fields = TEMPLATES[template]
    projected = [{key: row[key] for key in fields} for row in rows]
    projected.sort(key=lambda row: (row["source"], row["external_id"]))
    canonical = json.dumps(projected, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    title = "JavConnect " + hashlib.sha256(canonical.encode()).hexdigest()
    def rich(text):
        return [{"type": "text", "text": {"content": text}}]
    blocks = []
    for row in projected:
        value = "\n".join(f"{key}: {'' if row[key] is None else row[key]}" for key in fields)
        if len(value) > 1800:
            raise ValueError("Record too long")
        blocks.append({"object": "block", "type": "paragraph",
                       "paragraph": {"rich_text": rich(value)}})
    return {"parent": {"page_id": parent}, "properties": {"title": {"type": "title",
            "title": rich(title)}}, "children": blocks}


def find_delivery(grant, payload, *, transport=request):
    """Read-only reconciliation; a matching title is not content verification."""
    auth = _bearer(grant)
    parent = str(UUID(payload["parent"]["page_id"]))
    title = payload["properties"]["title"]["title"][0]["text"]["content"]
    cursor = None
    seen = set()
    for _ in range(20):
        query = {"page_size": 100}
        if cursor:
            query["start_cursor"] = cursor
        page = transport("GET", f"/v1/blocks/{parent}/children?" + urlencode(query), auth)
        matches = [str(UUID(item["id"])) for item in page["results"]
                   if item.get("type") == "child_page" and not item.get("in_trash")
                   and not item.get("archived") and item.get("child_page", {}).get("title") == title]
        if matches:
            return {"status": "existing", "page_id": matches[0]}
        if not page.get("has_more"):
            return {"status": "not_found"}
        cursor = page.get("next_cursor")
        if not valid_text(cursor, 200) or cursor in seen:
            raise ValueError("Invalid Notion pagination")
        seen.add(cursor)
    raise ValueError("Parent has too many children; choose a dedicated page")


def sync_pages(grant, payload, *, transport=request):
    existing = find_delivery(grant, payload, transport=transport)
    if existing["status"] == "existing":
        return existing
    # Never retry an ambiguous remote write automatically.
    created = transport("POST", "/v1/pages", _bearer(grant), payload)
    return {"status": "created", "page_id": str(UUID(created["id"]))}
