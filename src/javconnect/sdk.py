"""Independent offline SDK contracts."""
from dataclasses import dataclass, field
from enum import StrEnum
from typing import Protocol


def valid_text(value, limit, *, allow_empty=False):
    if not isinstance(value, str) or len(value) > limit or (not allow_empty and not value.strip()):
        return False
    try:
        value.encode('utf-8')
    except UnicodeError:
        return False
    return '\x00' not in value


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
            if not valid_text(field, limit):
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
        if not valid_text(self.query, 200, allow_empty=True):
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


@dataclass(frozen=True, slots=True)
class AccountGrant:
    """Result of a permitted authorization flow, never a password or cookie."""
    provider: str
    subject: str
    expires_at: int
    access_token: bytes = field(repr=False)

    def __post_init__(self):
        for value, limit in ((self.provider, 80), (self.subject, 200)):
            if not valid_text(value, limit):
                raise ValueError("Invalid account identity")
        if type(self.expires_at) is not int or not 0 < self.expires_at < 2**63:
            raise ValueError("Invalid expiration")
        if not isinstance(self.access_token, bytes) or not 1 <= len(self.access_token) <= 8192:
            raise ValueError("Invalid grant")


class AccountProvider(Protocol):
    """Contract only: implementations require separate source authorization review."""
    def complete_authorization(self, response: bytes) -> AccountGrant:
        """Validate the provider-authorized response and return a bounded grant."""


@dataclass(frozen=True, slots=True)
class CollectionSnapshot:
    """Explicitly supplied authorized metadata, not a live connection."""
    name: str
    records: tuple[Record, ...]

    def __post_init__(self):
        if not valid_text(self.name, 200):
            raise ValueError("Invalid collection name")
        if not isinstance(self.records, tuple) or len(self.records) > 500:
            raise ValueError("Invalid collection size")
        if any(not isinstance(r, Record) for r in self.records):
            raise ValueError("Invalid collection record")


class CollectionProvider(Protocol):
    def read_collection(self, grant: AccountGrant, collection_id: str) -> CollectionSnapshot:
        """Reserved for separately reviewed, permitted sources only."""
