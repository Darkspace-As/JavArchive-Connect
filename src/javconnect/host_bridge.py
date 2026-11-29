"""Versioned local host contract for explicitly public, non-explicit metadata.

No host-specific dependencies, credentials, network, private records or writes.
"""
import json

from javconnect import __version__
from javconnect.sdk import Record, SearchQuery
from javconnect.search import SearchService

PROTOCOL_VERSION = 1
MAX_REQUEST = 16_384
PLUGIN_ID = "javconnect.local.catalog"


def manifest():
    return {
        "plugin_id": PLUGIN_ID,
        "protocol_version": PROTOCOL_VERSION,
        "plugin_version": __version__,
        "transport": "local-stdio",
        "methods": ["manifest", "catalog.search", "catalog.detail"],
        "capabilities": {"guest_read": True, "network": False, "private_read": False,
                         "write": False, "credentials": False},
        "schema": "javconnect.public-metadata.v1",
    }


def _public(row):
    return {key: row[key] for key in ("id", "source", "external_id", "title")}


class HostBridge:
    """Trusted host-side adapter with fixed public-only projection."""

    def __init__(self, store):
        self._search = SearchService(store, demo=False)

    def dispatch(self, method, params):
        if not isinstance(params, dict):
            raise ValueError("Invalid params")
        if method == "manifest" and not params:
            return manifest()
        if method == "catalog.search":
            if set(params) - {"query", "limit", "offset"}:
                raise ValueError("Unsupported params")
            query = SearchQuery(params.get("query", ""), "local",
                                params.get("limit", 24), params.get("offset", 0))
            result = self._search.search(query)
            return {key: result[key] for key in ("total", "limit", "offset", "has_more")} | {
                "records": [_public(row) for row in result["records"]]}
        if method == "catalog.detail":
            if set(params) != {"source", "external_id"}:
                raise ValueError("Invalid detail params")
            record = Record(params["source"], params["external_id"], "validation")
            row = self._search.detail(record.source, record.external_id, "local")
            return {"record": _public(row) if row else None}
        raise ValueError("Unsupported method")


def _unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate key")
        result[key] = value
    return result


def handle(raw, bridge=None):
    """Decode one bounded request and emit one redacted response envelope."""
    request_id = None
    try:
        if not isinstance(raw, bytes) or len(raw) > MAX_REQUEST:
            raise ValueError("Invalid request size")
        req = json.loads(raw.decode("utf-8"), object_pairs_hook=_unique)
        if not isinstance(req, dict) or set(req) != {"id", "version", "method", "params"}:
            raise ValueError("Invalid envelope")
        if type(req["id"]) is not int or not 0 <= req["id"] <= 2**53 - 1:
            raise ValueError("Invalid request id")
        request_id = req["id"]
        if type(req["version"]) is not int or req["version"] != PROTOCOL_VERSION:
            return {"id": request_id, "version": PROTOCOL_VERSION, "error": "unsupported_version"}
        if not isinstance(req["method"], str) or not isinstance(req["params"], dict):
            raise ValueError("Invalid request")
        if req["method"] == "manifest" and not req["params"]:
            result = manifest()
        elif bridge is not None:
            result = bridge.dispatch(req["method"], req["params"])
        else:
            return {"id": request_id, "version": PROTOCOL_VERSION, "error": "catalog_unavailable"}
        return {"id": request_id, "version": PROTOCOL_VERSION, "result": result}
    except (ValueError, TypeError, KeyError, RecursionError):
        return {"id": request_id, "version": PROTOCOL_VERSION, "error": "invalid_request"}


def serve_once(input_stream, output_stream, bridge=None):
    """One request per process; stdout contains JSON only."""
    import sqlalchemy as sa
    raw = input_stream.readline(MAX_REQUEST + 1)
    try:
        response = handle(raw, bridge)
    except sa.exc.SQLAlchemyError:
        response = {"id": None, "version": PROTOCOL_VERSION, "error": "catalog_unavailable"}
    output_stream.write(json.dumps(response, ensure_ascii=True, separators=(",", ":")) + "\n")
    output_stream.flush()
    return 1 if "error" in response else 0



def main():
    """Standalone manifest or read-only SQLite adapter; never migrates."""
    import argparse
    import sqlite3
    import sys
    from pathlib import Path
    import sqlalchemy as sa
    from javconnect.storage import Store
    from javconnect.maintenance import doctor

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", type=Path, help="Existing trusted local SQLite file")
    args = parser.parse_args()
    engine = None
    bridge = None
    try:
        if args.catalog is not None:
            path = args.catalog
            if path.is_symlink() or not path.is_file():
                raise ValueError("Existing catalog required")
            uri = path.resolve(strict=True).as_uri() + "?mode=ro"
            def connect():
                conn = sqlite3.connect(uri, uri=True, timeout=5)
                conn.execute("PRAGMA query_only=ON")
                return conn
            engine = sa.create_engine("sqlite://", creator=connect, hide_parameters=True)
            store = Store(engine)
            if not doctor(engine)["ready"]:
                raise ValueError("Catalog schema not ready")
            bridge = HostBridge(store)
        return serve_once(sys.stdin.buffer, sys.stdout, bridge)
    except (ValueError, OSError, sa.exc.SQLAlchemyError, sqlite3.Error):
        sys.stdout.write(json.dumps({"id": None, "version": PROTOCOL_VERSION,
                                     "error": "catalog_unavailable"}) + "\n")
        return 1
    finally:
        if engine is not None:
            engine.dispose()


if __name__ == "__main__":
    raise SystemExit(main())
