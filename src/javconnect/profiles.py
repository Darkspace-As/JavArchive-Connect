"""Reusable, local-only knowledge export preferences; never store credentials,
destination paths, record IDs, or permission to write.
"""
import json
import os
import stat
from dataclasses import dataclass
from pathlib import Path

from javconnect.exporting import TEMPLATES, write_new
from javconnect.knowledge import TARGETS

MAX_PROFILE_BYTES = 4096


@dataclass(frozen=True, slots=True)
class KnowledgeProfile:
    target: str
    template: str = "detailed"
    conflict_copy: bool = False

    def __post_init__(self):
        if not isinstance(self.target, str) or not isinstance(self.template, str) or self.target not in TARGETS or self.template not in TEMPLATES:
            raise ValueError("Invalid knowledge profile options")
        if type(self.conflict_copy) is not bool or (self.conflict_copy and self.target != "obsidian"):
            raise ValueError("Invalid conflict option")

    def as_dict(self):
        return {"schema_version": 1, "target": self.target, "template": self.template,
                "conflict_copy": self.conflict_copy}


def parse_profile(raw):
    if not isinstance(raw, bytes) or len(raw) > MAX_PROFILE_BYTES:
        raise ValueError("Invalid profile size")
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("Duplicate profile key")
            result[key] = value
        return result
    try:
        obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
        if not isinstance(obj, dict) or set(obj) != {
            "schema_version", "target", "template", "conflict_copy"
        } or type(obj["schema_version"]) is not int or obj["schema_version"] != 1:
            raise ValueError("Unsupported profile schema")
        if not isinstance(obj["target"], str) or not isinstance(obj["template"], str):
            raise ValueError("Invalid profile text")
        return KnowledgeProfile(obj["target"], obj["template"], obj["conflict_copy"])
    except (UnicodeError, json.JSONDecodeError, RecursionError, TypeError):
        raise ValueError("Invalid profile") from None


def load_profile(path):
    path = Path(path)
    if not stat.S_ISREG(path.lstat().st_mode):
        raise ValueError("Profile must be a regular local file")
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    fd = os.open(path, flags)
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError("Profile must be a regular local file")
        return parse_profile(stream.read(MAX_PROFILE_BYTES + 1))


def save_profile(profile, path):
    if not isinstance(profile, KnowledgeProfile):
        raise ValueError("Invalid profile")
    raw = (json.dumps(profile.as_dict(), indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    write_new(path, raw, "json")
