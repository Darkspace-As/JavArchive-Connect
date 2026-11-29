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

from javconnect.sdk import AccountGrant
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
    token, refresh = result.get("access_token"), result.get("refresh_token")
    if not isinstance(token, str) or not token or not isinstance(refresh, str) or not refresh:
        raise ValueError("Notion did not return an authorized token pair")
    subject = str(UUID(result["bot_id"]))
    workspace = str(UUID(result["workspace_id"]))
    raw = json.dumps({"access_token": token, "refresh_token": refresh,
                      "workspace_id": workspace}).encode()
    return AccountGrant("notion", subject, int(time.time()) + LOCAL_GRANT_SECONDS, raw)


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


def sync_pages(grant, payload, *, transport=request):
    if grant.provider != "notion" or grant.expires_at <= int(time.time()):
        raise ValueError("Active Notion authorization required")
    token = json.loads(grant.access_token)["access_token"]
    if not isinstance(token, str) or not token or "\r" in token or "\n" in token:
        raise ValueError("Invalid stored authorization")
    auth = "Bearer " + token
    parent = payload["parent"]["page_id"]
    title = payload["properties"]["title"]["title"][0]["text"]["content"]
    cursor = None
    # Explicit parent only. A matching title is a conflict/skip, never overwrite.
    for _ in range(20):
        query = {"page_size": 100}
        if cursor:
            query["start_cursor"] = cursor
        page = transport("GET", f"/v1/blocks/{parent}/children?" + urlencode(query), auth)
        for item in page["results"]:
            if item.get("type") == "child_page" and item.get("child_page", {}).get("title") == title:
                return {"status": "existing", "page_id": str(UUID(item["id"]))}
        if not page.get("has_more"):
            break
        cursor = page.get("next_cursor")
        if not cursor:
            raise ValueError("Invalid Notion pagination")
    else:
        raise ValueError("Parent has too many children; choose a dedicated page")
    # No automatic retry after ambiguous network failure; inspect before rerun.
    created = transport("POST", "/v1/pages", auth, payload)
    return {"status": "created", "page_id": str(UUID(created["id"]))}
