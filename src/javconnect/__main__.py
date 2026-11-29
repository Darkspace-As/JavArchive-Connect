"""Loopback-only development server. Guest reads never require external login."""
import argparse
import json
import os
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlsplit

import sqlalchemy as sa

from javconnect import __version__
from javconnect.sdk import Record, StoragePolicy, SearchQuery
from javconnect.search import SearchService
from javconnect.web import ASSETS
from javconnect.storage import Store, migrate


class Handler(BaseHTTPRequestHandler):
    def respond(self, status, body):
        self.send_bytes(status, json.dumps(body, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def send_bytes(self, status, data, content_type):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        # Reject cross-origin browser requests and DNS rebinding.
        if self.headers.get("Host") != f"127.0.0.1:{self.server.server_port}" or self.headers.get("Origin"):
            return self.respond(403, {"error": "local access only"})
        path = urlsplit(self.path)
        if path.path == "/health":
            return self.respond(200, {"status": "ok", "version": __version__})
        if path.path in ASSETS and not path.query:
            content_type, data = ASSETS[path.path]
            return self.send_bytes(200, data, content_type)
        if path.path not in ("/catalog", "/search", "/record"):
            return self.respond(404, {"error": "not found"})
        store = getattr(self.server, "store", None)
        if store is None:
            return self.respond(503, {"error": "catalog unavailable"})
        try:
            if len(path.query) > 4096:
                raise ValueError("Invalid query")
            params = parse_qs(path.query, keep_blank_values=True, max_num_fields=4)
            if any(len(v) != 1 for v in params.values()):
                raise ValueError("Duplicate parameter")
            service = SearchService(store, demo=getattr(self.server, "demo", False))
            if path.path == "/search":
                if set(params) - {"q", "scope", "limit", "offset"}:
                    raise ValueError("Invalid parameters")
                result = service.search(SearchQuery(params.get("q", [""])[0],
                    params.get("scope", ["local"])[0], int(params.get("limit", ["24"])[0]),
                    int(params.get("offset", ["0"])[0])))
                return self.respond(200, result)
            if path.path == "/record":
                if set(params) != {"source", "external_id", "origin"}:
                    raise ValueError("Invalid parameters")
                result = service.detail(params["source"][0], params["external_id"][0], params["origin"][0])
                return self.respond(200 if result else 404, result or {"error": "not found"})
            if set(params) - {"q", "limit", "offset"} or any(len(v) != 1 for v in params.values()):
                raise ValueError("Invalid parameters")
            rows = store.guest_page(query=params.get("q", [""])[0],
                                    limit=int(params.get("limit", ["24"])[0]),
                                    offset=int(params.get("offset", ["0"])[0]))
        except ValueError:
            return self.respond(400, {"error": "invalid query"})
        except sa.exc.SQLAlchemyError:
            return self.respond(503, {"error": "catalog unavailable"})
        return self.respond(200, {"records": rows})

    def log_message(self, format, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["serve", "migrate", "seed-demo"], nargs="?", default="serve")
    parser.add_argument("--demo-provider", action="store_true", help="Enable synthetic demo only")
    args = parser.parse_args()
    url = os.getenv("JAVCONNECT_DATABASE_URL")
    if not url:
        root = Path.home() / ".javconnect"
        root.mkdir(mode=0o700, exist_ok=True)
        if root.is_symlink() or not root.is_dir() or root.stat().st_mode & 0o077:
            raise SystemExit("Use a private database directory")
        path = root / "catalog.sqlite"
        if path.is_symlink():
            raise SystemExit("Symlink database path rejected")
        if not path.exists():
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            os.close(fd)
        if not path.is_file() or path.stat().st_mode & 0o077:
            raise SystemExit("Use a private database file")
        url = sa.URL.create("sqlite", database=str(path))
    engine = sa.create_engine(url)
    store = Store(engine)
    try:
        if args.action == "migrate":
            migrate(engine)
        elif args.action == "seed-demo":
            store.save((Record("fixture", "DEMO-001", "Synthetic museum catalog example"),),
                       policy=StoragePolicy.SAVE, guest_visible=True)
        else:
            with HTTPServer(("127.0.0.1", 8765), Handler) as server:
                server.store = store
                server.demo = args.demo_provider
                print("Development catalog: http://127.0.0.1:8765/", flush=True)
                server.serve_forever()
    finally:
        engine.dispose()


if __name__ == "__main__":
    main()
