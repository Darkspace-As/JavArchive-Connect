"""Independent offline SDK contracts."""
from dataclasses import dataclass
from enum import StrEnum
from typing import Protocol


class StoragePolicy(StrEnum):
    PREVIEW = "preview"
    SAVE = "save"


@dataclass(frozen=True, slots=True)
class Record:
    source: str
    external_id: str
    title: str

    def __post_init__(self) -> None:
        for field, limit in ((self.source, 80), (self.external_id, 200), (self.title, 500)):
            if not isinstance(field, str) or not field.strip() or len(field) > limit:
                raise ValueError("Invalid record field")


class ImportAdapter(Protocol):
    def parse(self, payload: bytes) -> tuple[Record, ...]:
        """Parse explicitly supplied authorized structured data."""


class StorageAdapter(Protocol):
    def save(self, records: tuple[Record, ...], *, policy: StoragePolicy = StoragePolicy.PREVIEW,
             guest_visible: bool = False) -> tuple[Record, ...]:
        """Preview by default; persist only with explicit SAVE policy."""


class ExportAdapter(Protocol):
    def render(self, records: tuple[Record, ...]) -> bytes:
        """Render explicitly selected records without storing them."""


@dataclass(frozen=True, slots=True)
class SearchQuery:
    query: str = ""
    scope: str = "local"
    limit: int = 24
    offset: int = 0

    def __post_init__(self):
        if not isinstance(self.query, str) or len(self.query) > 200:
            raise ValueError("Invalid query")
        if self.scope not in ("local", "demo", "all"):
            raise ValueError("Invalid scope")
        if type(self.limit) is not int or not 1 <= self.limit <= 100:
            raise ValueError("Invalid limit")
        if type(self.offset) is not int or not 0 <= self.offset <= 100000:
            raise ValueError("Invalid offset")


class SearchProvider(Protocol):
    """Read-only bounded contract for trusted non-explicit metadata."""
    def search(self, query: SearchQuery) -> tuple[Record, ...]:
        """Return a bounded batch; no persistence or authentication implied."""
