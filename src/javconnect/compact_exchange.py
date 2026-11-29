"""Explicit portable compact metadata exchange; never grants public visibility."""
import json
from javconnect.sdk import Record, CollectionSnapshot

MAX_COMPACT = 512 * 1024

def parse_compact(raw, name="Imported local references"):
    if not isinstance(raw, bytes) or not 1 <= len(raw) <= MAX_COMPACT:
        raise ValueError("Invalid compact size")
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("Duplicate key")
            result[key] = value
        return result
    try:
        obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
        if not isinstance(obj, dict) or set(obj) != {"schema_version", "records"}:
            raise ValueError("Invalid compact fields")
        if type(obj["schema_version"]) is not int or obj["schema_version"] != 1:
            raise ValueError("Unsupported schema")
        rows = obj["records"]
        if not isinstance(rows, list) or not 1 <= len(rows) <= 100:
            raise ValueError("Invalid compact record count")
        records, seen = [], set()
        for row in rows:
            if not isinstance(row, dict) or set(row) != {"source", "external_id", "title"}:
                raise ValueError("Invalid compact record")
            record = Record(**row)
            key = (record.source, record.external_id)
            if key in seen:
                raise ValueError("Duplicate record")
            seen.add(key)
            records.append(record)
        return CollectionSnapshot(name, tuple(records))
    except (UnicodeError, RecursionError, TypeError) as exc:
        raise ValueError("Invalid compact JSON") from exc
