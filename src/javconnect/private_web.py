"""Separate, explicitly started loopback-only private workspace."""
import hmac
import json
import os
import secrets
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

import sqlalchemy as sa

from javconnect import __version__
from javconnect.accounts import AccountService, GrantUnavailable, key_file
from javconnect.collections import CollectionService
from javconnect.exporting import render, select_records
from javconnect.notion_ledger import DeliveryLedger, payload_digest
from javconnect.notion_sync import list_pages, plan
from javconnect.private_assets import ASSETS

OWNER = "local-operator"
MAX_BODY = 131072


class Workspace:
    def __init__(self, engine, accounts=None):
        self.engine = engine
        self.library = CollectionService(engine, OWNER)
        self.accounts = accounts
        self.ledger = DeliveryLedger(engine, OWNER)
        self.preview = None

    def call(self, action, p):
        lib = self.library
        def fields(*keys):
            if set(p) != set(keys):
                raise ValueError("Invalid fields")
        def authorized():
            if self.accounts is None:
                raise ValueError("Vault not configured")
            return self.accounts
        if action == "settings":
            fields()
            return {"version": __version__, "vault_configured": self.accounts is not None,
                    "mode": "local-operator", "expires_minutes": 30}
        if action == "library":
            fields("query", "favorite_only", "status", "offset")
            rows = lib.library(query=p["query"], favorite_only=p["favorite_only"],
                               status=p["status"], limit=51, offset=p["offset"])
            return {"records": rows[:50], "has_more": len(rows) > 50}
        if action == "collections":
            fields()
            return lib.lists()
        if action == "items":
            fields("collection_id")
            return lib.items(p["collection_id"])[:500]
        if action == "collection-create":
            fields("name")
            return {"id": lib.create(p["name"])}
        if action in ("collection-add", "collection-remove"):
            fields("collection_id", "id")
            fn = lib.add if action == "collection-add" else lib.remove
            fn(p["collection_id"], p["id"])
            return {"ok": True}
        if action == "collection-rename":
            fields("collection_id", "name")
            lib.rename(p["collection_id"], p["name"])
            return {"ok": True}
        if action == "favorite":
            fields("id", "enabled")
            lib.favorite(p["id"], enabled=p["enabled"])
            return {"ok": True}
        if action == "status":
            fields("id", "status")
            lib.set_status(p["id"], p["status"])
            return {"ok": True}
        if action == "note":
            fields("id")
            return {"note": lib.note(p["id"])}
        if action == "note-save":
            fields("id", "note", "expected")
            if not isinstance(p["expected"], str):
                raise ValueError("Expected note required")
            lib.set_note(p["id"], p["note"], expected=p["expected"])
            return {"ok": True}
        if action == "accounts":
            fields()
            return authorized().list(OWNER)
        if action == "disconnect":
            fields("account_id")
            return {"removed": authorized().disconnect(OWNER, p["account_id"])}
        if action == "export":
            fields("ids", "format", "template")
            if p["format"] not in ("md", "json", "csv"):
                raise ValueError("Unsupported browser export")
            rows = select_records(self.engine, OWNER, ids=p["ids"])
            data = render(rows, p["format"], template=p["template"])
            return {"filename": "catalog." + p["format"], "text": data.decode("utf-8")}
        if action == "notion-pages":
            fields("account_id", "query", "cursor")
            return list_pages(authorized().grant(OWNER, p["account_id"]), p["query"], p["cursor"])
        if action in ("notion-preview", "notion-sync"):
            fields("account_id", "ids", "parent_id", "confirmed", *(() if action == "notion-preview" else ("ticket",)))
            if type(p["confirmed"]) is not bool or p["confirmed"] != (action == "notion-sync"):
                raise ValueError("Explicit confirmation required")
            rows = select_records(self.engine, OWNER, ids=p["ids"])
            payload = plan(rows, p["parent_id"])
            digest = payload_digest(payload)
            ids = tuple(sorted(row["id"] for row in rows))
            binding = (p["account_id"], ids, payload["parent"]["page_id"], digest)
            if action == "notion-preview":
                grant = authorized().grant(OWNER, p["account_id"])
                if grant.provider != "notion":
                    raise ValueError("Notion authorization required")
                ticket = secrets.token_urlsafe(32)
                self.preview = (ticket, binding, time.monotonic() + 120)
                return {"count": len(rows), "parent_id": payload["parent"]["page_id"], "ticket": ticket}
            previous, self.preview = self.preview, None
            if (previous is None or not isinstance(p["ticket"], str) or not hmac.compare_digest(p["ticket"].encode(), previous[0].encode())
                    or previous[1] != binding or previous[2] <= time.monotonic()):
                raise ValueError("Fresh matching preview required")
            return self.ledger.send(authorized(), p["account_id"], p["ids"], p["parent_id"], expected_digest=digest)
        if action == "notion-history":
            fields()
            return self.ledger.history(limit=100)
        raise ValueError("Unsupported action")


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate field")
        result[key] = value
    return result


class PrivateHandler(BaseHTTPRequestHandler):
    def setup(self):
        self.request.settimeout(10)
        super().setup()

    def log_message(self, *args):
        pass

    def send_data(self, status, data, mime):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def respond(self, status, value):
        self.send_data(status, json.dumps(value, ensure_ascii=True).encode(), "application/json")

    def local(self):
        return self.headers.get_all("Host") == [f"127.0.0.1:{self.server.server_port}"]

    def do_GET(self):
        if not self.local() or self.headers.get("Origin") is not None:
            return self.respond(403, {"error": "local_only"})
        if self.path not in ASSETS:
            return self.respond(404, {"error": "not_found"})
        mime, data = ASSETS[self.path]
        self.send_data(200, data, mime)

    def do_POST(self):
        origin = f"http://127.0.0.1:{self.server.server_port}"
        if not self.local() or self.headers.get_all("Origin") != [origin] or self.path != "/api":
            return self.respond(403, {"error": "local_only"})
        auth = self.headers.get_all("Authorization") or []
        if (len(auth) != 1 or time.monotonic() >= self.server.deadline or
                not hmac.compare_digest(auth[0].encode("utf-8"), ("Bearer " + self.server.token).encode())):
            return self.respond(401, {"error": "session_required"})
        try:
            lengths = self.headers.get_all("Content-Length") or []
            if self.headers.get("Transfer-Encoding") or len(lengths) != 1:
                raise ValueError("Invalid request length")
            size = int(lengths[0])
            if not 1 <= size <= MAX_BODY or self.headers.get("Content-Type") != "application/json":
                raise ValueError("Invalid body")
            raw = self.rfile.read(size)
            if len(raw) != size:
                raise ValueError("Truncated request")
            req = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
            if not isinstance(req, dict) or set(req) != {"action", "params"} or not isinstance(req["action"], str) or not isinstance(req["params"], dict):
                raise ValueError("Invalid request")
            if time.monotonic() >= self.server.deadline:
                return self.respond(401, {"error": "session_required"})
            result = self.server.workspace.call(req["action"], req["params"])
            if req["action"] == "settings":
                result["remaining_seconds"] = max(0, int(self.server.deadline - time.monotonic()))
        except (ValueError, TypeError, KeyError, AttributeError, RecursionError, OSError, GrantUnavailable, sa.exc.SQLAlchemyError):
            return self.respond(400, {"error": "operation_failed"})
        self.respond(200, {"result": result})


def serve_private(engine):
    location = os.getenv("JAVCONNECT_VAULT_KEY_FILE")
    account_service = None
    if location:
        account_service = AccountService(engine, key_file(Path(location)))
    with HTTPServer(("127.0.0.1", 8767), PrivateHandler) as server:
        server.workspace = Workspace(engine, account_service)
        server.token = secrets.token_urlsafe(32)
        server.deadline = time.monotonic() + 1800
        server.timeout = 1
        print("Private workspace: http://127.0.0.1:8767/", flush=True)
        print("30-minute local access token (do not share): " + server.token, flush=True)
        while time.monotonic() < server.deadline:
            server.handle_request()
