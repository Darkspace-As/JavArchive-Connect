"""Reference client for the trusted local public-metadata subprocess.

No remote providers, private data, credentials, or writes. The subprocess
must be installed and trusted; response checks are not a sandbox.
"""
import json
import subprocess
import sys
from pathlib import Path
from uuid import UUID

from javconnect.sdk import Record, SearchQuery, valid_text

MAX_RESPONSE = 1_048_576
PROTOCOL = 1
ERRORS = {"invalid_request", "unsupported_version", "catalog_unavailable"}


class HostUnavailable(RuntimeError):
    """Safe error category for a host application to render."""


def _unique(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError("Duplicate response key")
        obj[key] = value
    return obj


class LocalTransport:
    def __init__(self, catalog=None, *, timeout=10):
        if type(timeout) not in (int, float) or not 0 < timeout <= 30:
            raise ValueError("Invalid subprocess timeout")
        self.catalog = Path(catalog).absolute() if catalog is not None else None
        self.timeout = timeout

    def __call__(self, raw):
        args = [sys.executable, "-m", "javconnect.host_bridge"]
        if self.catalog is not None:
            args.extend(["--catalog", str(self.catalog)])
        try:
            result = subprocess.run(args, input=raw + b"\n", stdout=subprocess.PIPE,
                                    stderr=subprocess.DEVNULL, timeout=self.timeout, check=False)
        except (OSError, subprocess.TimeoutExpired):
            raise HostUnavailable("plugin_unavailable") from None
        # Trusted local executable; this is a post-capture protocol size check.
        if len(result.stdout) > MAX_RESPONSE:
            raise HostUnavailable("invalid_response")
        return result.stdout, result.returncode


def _record(row):
    if not isinstance(row, dict) or set(row) != {"id", "source", "external_id", "title"}:
        raise ValueError("Invalid public record")
    item = Record(row["source"], row["external_id"], row["title"])
    uid = str(UUID(row["id"]))
    return {"id": uid, "source": item.source, "external_id": item.external_id, "title": item.title}


class HostClient:
    def __init__(self, transport):
        self.transport = transport

    def _call(self, method, params):
        raw = json.dumps({"id": 1, "version": PROTOCOL, "method": method,
                          "params": params}, ensure_ascii=True).encode()
        try:
            body, status = self.transport(raw)
            if not isinstance(body, bytes) or len(body) > MAX_RESPONSE:
                raise ValueError("Invalid response size")
            response = json.loads(body.decode("utf-8"), object_pairs_hook=_unique)
            if not isinstance(response, dict) or type(response.get("version")) is not int or response["version"] != PROTOCOL:
                raise ValueError("Invalid protocol")
            if set(response) == {"id", "version", "error"}:
                if response["id"] not in (1, None) or type(response["id"]) not in (int, type(None)):
                    raise ValueError("Invalid response id")
                error = response["error"]
                if status == 0 or error not in ERRORS or (response["id"] is None and error != "catalog_unavailable"):
                    raise ValueError("Invalid error response")
                raise HostUnavailable(error)
            if set(response) != {"id", "version", "result"} or type(response["id"]) is not int or response["id"] != 1 or status != 0:
                raise ValueError("Invalid response envelope")
            if not isinstance(response["result"], dict):
                raise ValueError("Invalid result")
            return response["result"]
        except (ValueError, TypeError, KeyError, AttributeError, RecursionError):
            raise HostUnavailable("invalid_response") from None

    def manifest(self):
        result = self._call("manifest", {})
        expected = {"guest_read": True, "network": False, "private_read": False,
                    "write": False, "credentials": False}
        caps = result.get("capabilities")
        if (result.get("plugin_id") != "javconnect.local.catalog" or
            type(result.get("protocol_version")) is not int or result["protocol_version"] != PROTOCOL or
            result.get("schema") != "javconnect.public-metadata.v1" or
            result.get("transport") != "local-stdio" or
            not valid_text(result.get("plugin_version"), 80) or
            result.get("methods") != ["manifest", "catalog.search", "catalog.detail"] or
            not isinstance(caps, dict) or set(caps) != set(expected) or
            any(caps[key] is not value for key, value in expected.items())):
            raise HostUnavailable("incompatible_plugin")
        return {"plugin_id": result["plugin_id"], "plugin_version": result["plugin_version"],
                "protocol_version": PROTOCOL, "capabilities": expected}

    def search(self, query="", *, limit=24, offset=0):
        q = SearchQuery(query, "local", limit, offset)
        result = self._call("catalog.search", {"query": q.query, "limit": q.limit, "offset": q.offset})
        try:
            if set(result) != {"records", "total", "limit", "offset", "has_more"}:
                raise ValueError("Unexpected search fields")
            rows = result["records"]
            total = result["total"]
            if (not isinstance(rows, list) or len(rows) > limit or type(total) is not int or total < 0 or
                type(result["limit"]) is not int or result["limit"] != limit or
                type(result["offset"]) is not int or result["offset"] != offset or
                type(result["has_more"]) is not bool or len(rows) != min(limit, max(0, total-offset)) or
                result["has_more"] != (offset + len(rows) < total)):
                raise ValueError("Invalid pagination")
            records = [_record(row) for row in rows]
            if len({(r["source"], r["external_id"]) for r in records}) != len(records):
                raise ValueError("Duplicate records")
            next_offset = offset + len(records) if result["has_more"] else None
            if next_offset is not None and next_offset > 100000:
                next_offset = None
            return {"records": records, "total": total, "limit": limit, "offset": offset,
                    "has_more": result["has_more"], "next_offset": next_offset}
        except (ValueError, TypeError, KeyError, AttributeError):
            raise HostUnavailable("invalid_response") from None

    def detail(self, source, external_id):
        identity = Record(source, external_id, "validation")
        result = self._call("catalog.detail", {"source": identity.source, "external_id": identity.external_id})
        try:
            if set(result) != {"record"}:
                raise ValueError("Unexpected detail fields")
            if result["record"] is None:
                return None
            row = _record(result["record"])
            if (row["source"], row["external_id"]) != (source, external_id):
                raise ValueError("Wrong record identity")
            return row
        except (ValueError, TypeError, KeyError, AttributeError):
            raise HostUnavailable("invalid_response") from None
