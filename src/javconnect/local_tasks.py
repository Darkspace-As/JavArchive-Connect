"""Explicit offline snapshot runs with private, immutable result receipts."""
import hashlib
import json
from pathlib import Path
from time import time
from uuid import uuid4

from javconnect.collections import MAX_FILE, parse_collection
from javconnect.exporting import write_new
from javconnect.sync import SyncService


def read_snapshot(path):
    with Path(path).open("rb") as stream:
        raw = stream.read(MAX_FILE + 1)
    return parse_collection(raw), hashlib.sha256(raw).hexdigest()


def run_snapshot(engine, owner, path, *, stage=False, receipt_dir=None, expected_digest=None):
    """Preview by default. Stage only on explicit request; no remote requests."""
    if type(stage) is not bool:
        raise ValueError("Invalid stage flag")
    if stage != (receipt_dir is not None):
        raise ValueError("Staging requires an explicit private receipt directory")
    snapshot, digest = read_snapshot(path)
    if expected_digest is not None and digest != expected_digest:
        raise ValueError("Snapshot changed since preview")
    service = SyncService(engine, owner)
    if not stage:
        return {**service.compare(snapshot), "sha256": digest}
    root = Path(receipt_dir)
    if not root.is_dir() or root.is_symlink() or root.stat().st_mode & 0o077:
        raise ValueError("Use an existing private receipt directory")
    run_id = uuid4().hex
    start = int(time())
    def receipt(suffix, payload):
        write_new(root / f"{run_id}-{suffix}.json",
                  (json.dumps(payload, sort_keys=True) + "\n").encode(), "json")
    # Record an attempt before database work. A missing result means interrupted
    # or unconfirmed, not a failed transaction. Re-running is idempotent.
    receipt("attempt", {"run_id": run_id, "sha256": digest, "started_at": start})
    try:
        result = service.compare(snapshot, stage=True)
    except Exception:
        receipt("result", {"run_id": run_id, "status": "failed", "ended_at": int(time())})
        raise
    counts = {}
    for row in result["changes"]:
        status = row["status"]
        counts[status] = counts.get(status, 0) + 1
    receipt("result", {"run_id": run_id, "status": "staged", "counts": counts,
                       "ended_at": int(time())})
    return {**result, "run_id": run_id, "counts": counts}
