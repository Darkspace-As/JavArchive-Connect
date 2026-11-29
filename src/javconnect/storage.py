"""Explicit storage, separate personal data, and read-only guest projections."""
from pathlib import Path
from uuid import uuid4

import sqlalchemy as sa
from alembic import command
from alembic.config import Config
from sqlalchemy.dialects import sqlite, postgresql

from javconnect.sdk import Record, StoragePolicy, valid_text

metadata = sa.MetaData()
records = sa.Table(
    "records", metadata,
    sa.Column("id", sa.String(36), primary_key=True),
    sa.Column("title", sa.String(500), nullable=False),
    sa.Column("guest_visible", sa.Boolean, nullable=False, server_default=sa.false()),
    sa.Column("title_locked", sa.Boolean, nullable=False, server_default=sa.false()),
    sa.Column("revision", sa.Integer, nullable=False, server_default="0"),
)
sources = sa.Table(
    "source_mappings", metadata,
    sa.Column("source", sa.String(80), primary_key=True),
    sa.Column("external_id", sa.String(200), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), nullable=False),
)
personal = sa.Table(
    "personal_records", metadata,
    sa.Column("owner", sa.String(100), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
    sa.Column("note", sa.Text, nullable=False, server_default=""),
)

accounts = sa.Table(
    "external_accounts", metadata,
    sa.Column("id", sa.String(36), primary_key=True),
    sa.Column("owner", sa.String(100), nullable=False),
    sa.Column("provider", sa.String(80), nullable=False),
    sa.Column("subject", sa.String(200), nullable=False),
    sa.UniqueConstraint("owner", "provider", "subject", name="uq_account_identity"),
)
credentials = sa.Table(
    "account_credentials", metadata,
    sa.Column("account_id", sa.String(36), sa.ForeignKey("external_accounts.id"), primary_key=True),
    sa.Column("nonce", sa.LargeBinary, nullable=False),
    sa.Column("ciphertext", sa.LargeBinary, nullable=False),
    sa.Column("expires_at", sa.BigInteger, nullable=False),
)


collections = sa.Table(
    "collections", metadata,
    sa.Column("id", sa.String(36), primary_key=True),
    sa.Column("owner", sa.String(100), nullable=False),
    sa.Column("name", sa.String(200), nullable=False),
    sa.UniqueConstraint("owner", "name", name="uq_collection_owner_name"),
)
collection_items = sa.Table(
    "collection_items", metadata,
    sa.Column("collection_id", sa.String(36), sa.ForeignKey("collections.id"), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
)
favorites = sa.Table(
    "favorites", metadata,
    sa.Column("owner", sa.String(100), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
)
record_states = sa.Table(
    "record_states", metadata,
    sa.Column("owner", sa.String(100), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
    sa.Column("status", sa.String(20), nullable=False),
    sa.CheckConstraint("status IN ('planned', 'in_progress', 'completed', 'archived')", name="ck_record_status"),
)
followings = sa.Table(
    "followings", metadata,
    sa.Column("owner", sa.String(100), primary_key=True),
    sa.Column("source", sa.String(80), primary_key=True),
    sa.Column("external_id", sa.String(200), primary_key=True),
    sa.Column("label", sa.String(200), nullable=False),
)


sync_changes = sa.Table(
    "sync_changes", metadata,
    sa.Column("id", sa.String(64), primary_key=True),
    sa.Column("owner", sa.String(100), nullable=False),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), nullable=False),
    sa.Column("base_revision", sa.Integer, nullable=False),
    sa.Column("old_title", sa.String(500), nullable=False),
    sa.Column("new_title", sa.String(500), nullable=False),
    sa.Column("status", sa.String(16), nullable=False),
    sa.Column("created_at", sa.BigInteger, nullable=False),
    sa.Column("resolved_at", sa.BigInteger),
    sa.CheckConstraint("status IN ('pending', 'accepted', 'ignored', 'stale')", name="ck_sync_status"),
    sa.Index("ix_sync_owner_status", "owner", "status"),
)


notion_deliveries = sa.Table(
    "notion_deliveries", metadata,
    sa.Column("id", sa.String(64), primary_key=True),
    sa.Column("account_id", sa.String(36), sa.ForeignKey("external_accounts.id"), nullable=False),
    sa.Column("parent_id", sa.String(36), nullable=False),
    sa.Column("digest", sa.String(64), nullable=False),
    sa.Column("template", sa.String(20), nullable=False),
    sa.Column("status", sa.String(16), nullable=False),
    sa.Column("page_id", sa.String(36)),
    sa.Column("created_at", sa.BigInteger, nullable=False),
    sa.Column("updated_at", sa.BigInteger, nullable=False),
    sa.CheckConstraint("status IN ('pending', 'uncertain', 'created', 'existing')", name="ck_notion_delivery_status"),
    sa.Index("ix_notion_delivery_account", "account_id", "created_at"),
)
notion_delivery_items = sa.Table(
    "notion_delivery_items", metadata,
    sa.Column("delivery_id", sa.String(64), sa.ForeignKey("notion_deliveries.id"), primary_key=True),
    sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
)


def migrate(engine):
    """Upgrade an operator-selected database; never downgrade or delete data."""
    cfg = Config()
    cfg.set_main_option("script_location", str(Path(__file__).parent / "migrations"))
    with engine.begin() as conn:
        cfg.attributes["connection"] = conn
        command.upgrade(cfg, "head")


class Store:
    def __init__(self, engine):
        if engine.dialect.name not in {"sqlite", "postgresql"}:
            raise ValueError("Unsupported database")
        self.engine = engine
        if engine.dialect.name == "sqlite":
            @sa.event.listens_for(engine, "connect")
            def foreign_keys(dbapi_connection, _):
                dbapi_connection.execute("PRAGMA foreign_keys=ON")

    def save(self, batch: tuple[Record, ...], *, policy=StoragePolicy.PREVIEW,
             guest_visible=False) -> tuple[Record, ...]:
        """Preview is strictly in-memory. Existing records are never overwritten."""
        if not isinstance(policy, StoragePolicy) or type(guest_visible) is not bool:
            raise ValueError("Explicit storage policy required")
        if len(batch) > 500 or any(not isinstance(item, Record) for item in batch):
            raise ValueError("Invalid batch")
        if policy == StoragePolicy.PREVIEW:
            return batch
        insert = sqlite.insert if self.engine.dialect.name == "sqlite" else postgresql.insert
        with self.engine.begin() as conn:
            for item in batch:
                # Insert a candidate row then atomically claim the source identity.
                # Losing concurrent inserts discard only their own new candidate.
                uid = str(uuid4())
                conn.execute(records.insert().values(
                    id=uid, title=item.title, guest_visible=guest_visible))
                result = conn.execute(insert(sources).values(
                    source=item.source, external_id=item.external_id, record_id=uid
                ).on_conflict_do_nothing(index_elements=["source", "external_id"])
                    .returning(sources.c.record_id))
                if result.scalar_one_or_none() is None:
                    conn.execute(records.delete().where(records.c.id == uid))
        return batch

    def guest_page(self, *, query="", limit=24, offset=0):
        """Only explicitly visible local metadata; no owner fields or remote calls."""
        if not valid_text(query, 200, allow_empty=True):
            raise ValueError("Invalid query")
        if type(limit) is not int or type(offset) is not int or not 1 <= limit <= 100 or not 0 <= offset <= 100000:
            raise ValueError("Invalid pagination")
        stmt = sa.select(records.c.id, records.c.title, sources.c.source,
                         sources.c.external_id).select_from(records.join(sources)).where(
                             records.c.guest_visible.is_(True))
        if query.strip():
            stmt = stmt.where(sa.or_(
                records.c.title.icontains(query.strip(), autoescape=True),
                sources.c.external_id.icontains(query.strip(), autoescape=True)))
        stmt = stmt.order_by(records.c.title, records.c.id).limit(limit).offset(offset)
        with self.engine.connect() as conn:
            return [dict(row) for row in conn.execute(stmt).mappings()]


    def guest_find(self, source, external_id):
        stmt = sa.select(records.c.id, records.c.title, sources.c.source,
                         sources.c.external_id).select_from(records.join(sources)).where(
                             records.c.guest_visible.is_(True),
                             sources.c.source == source, sources.c.external_id == external_id)
        with self.engine.connect() as conn:
            row = conn.execute(stmt).mappings().first()
            return dict(row) if row else None

    def guest_search(self, *, query="", limit=24, offset=0):
        """Return visible-only count and page."""
        if not valid_text(query, 200, allow_empty=True):
            raise ValueError("Invalid query")
        if type(limit) is not int or type(offset) is not int or not 1 <= limit <= 100 or not 0 <= offset <= 100000:
            raise ValueError("Invalid pagination")
        stmt = sa.select(records.c.id, records.c.title, sources.c.source,
                         sources.c.external_id).select_from(records.join(sources)).where(
                             records.c.guest_visible.is_(True))
        if query.strip():
            stmt = stmt.where(sa.or_(
                records.c.title.icontains(query.strip(), autoescape=True),
                sources.c.external_id.icontains(query.strip(), autoescape=True)))
        with self.engine.connect() as conn:
            total = conn.scalar(sa.select(sa.func.count()).select_from(stmt.subquery()))
            rows = conn.execute(stmt.order_by(records.c.title, records.c.id)
                                .limit(limit).offset(offset)).mappings()
            return total, [dict(row) for row in rows]
