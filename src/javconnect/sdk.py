"""Initial offline contracts. No network or persistence implementation."""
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
    def save(self, records: tuple[Record, ...]) -> None:
        """Persist only after explicit confirmation."""


class ExportAdapter(Protocol):
    def render(self, records: tuple[Record, ...]) -> bytes:
        """Render explicitly selected records without storing them."""
