"""Offline knowledge-file delivery for authorized non-explicit catalog records.

No network, account tokens, automatic sync, or modification of existing notes.
"""
import hashlib
import os
import stat
import json
from pathlib import Path

from javconnect.exporting import MAX_RECORDS, TEMPLATES, render, write_new

TARGETS = ("obsidian", "notion")


def _digest(data):
    return hashlib.sha256(data).hexdigest()


def _files(rows, target, template):
    if target not in TARGETS or template not in TEMPLATES or not 1 <= len(rows) <= MAX_RECORDS:
        raise ValueError("Invalid knowledge export")
    if target == "notion":
        # Content-based name makes an identical import package repeatable.
        data = render(rows, "csv", template=template)
        return [(f"catalog-{_digest(data)}.csv", data, "csv")]
    files = []
    seen = set()
    for row in rows:
        identity = json.dumps([row["source"], row["external_id"]],
                              ensure_ascii=False, separators=(",", ":")).encode()
        name = f"catalog-{_digest(identity)}.md"
        if name in seen:
            raise ValueError("Duplicate export identity")
        seen.add(name)
        files.append((name, render([row], "md", template=template), "md"))
    return files


def _state(path, data):
    # Never follow a pre-existing note link or open a device/FIFO.
    try:
        info = path.lstat()
    except FileNotFoundError:
        return "new"
    if not stat.S_ISREG(info.st_mode) or info.st_size != len(data):
        return "conflict"
    if not hasattr(os, "O_NOFOLLOW"):
        return "conflict"
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                return "conflict"
            return "unchanged" if stream.read(len(data) + 1) == data else "conflict"
    except OSError:
        return "conflict"


def deliver(rows, target, directory, *, template="detailed", write=False, conflict_copy=False):
    """Plan or deliver files in an explicit existing local directory.

    Identical files are skipped; conflicts are reported without being changed.
    Each successful publication is atomic, not the entire batch.
    """
    if type(write) is not bool or type(conflict_copy) is not bool:
        raise ValueError("Explicit write and conflict flags required")
    if conflict_copy and target != "obsidian":
        raise ValueError("Conflict copies apply only to Markdown notes")
    root = Path(directory)
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Choose an existing local directory, not a symlink")
    root = root.resolve(strict=True)
    files = _files(rows, target, template)
    results = []
    for name, data, fmt in files:
        path = root / name
        state = _state(path, data)
        original = None
        if conflict_copy and state == "conflict":
            original = name
            name = f"{path.stem}-revision-{_digest(data)}.md"
            path = root / name
            state = _state(path, data)
        if write and state == "new":
            try:
                write_new(path, data, fmt)
                state = "created"
            except FileExistsError:
                state = _state(path, data)
                if state == "new":
                    state = "conflict"
            except OSError:
                state = "failed"
        item = {"file": name, "status": state, "bytes": len(data)}
        if original is not None:
            item["preserved_original"] = original
        results.append(item)
    counts = {state: sum(item["status"] == state for item in results)
              for state in ("new", "created", "unchanged", "conflict", "failed")}
    return {"target": target, "write_requested": write, "counts": counts,
            "files": results, "preserved_originals": sum("preserved_original" in item for item in results)}
