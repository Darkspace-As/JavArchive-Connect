"""Private local operator collections; no remote calls or HTTP writes."""
import json
from uuid import uuid4

import sqlalchemy as sa
from sqlalchemy.dialects import sqlite, postgresql

from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy, valid_text
from javconnect.storage import records, sources, personal, collections, collection_items, favorites, record_states, followings

MAX_FILE = 1024 * 1024


def parse_collection(payload: bytes):
    """Strict, bounded JSON file. Unknown fields (including credentials) rejected."""
    if not isinstance(payload, bytes) or len(payload) > MAX_FILE:
        raise ValueError("Invalid collection file size")

    def unique_pairs(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("Duplicate JSON field")
            result[key] = value
        return result

    try:
        obj = json.loads(payload.decode("utf-8"), object_pairs_hook=unique_pairs)
        if not isinstance(obj, dict) or set(obj) != {"name", "records"}:
            raise ValueError("Invalid collection format")
        if not isinstance(obj["records"], list) or len(obj["records"]) > 500:
            raise ValueError("Invalid collection size")
        seen = {}
        for row in obj["records"]:
            if not isinstance(row, dict) or set(row) != {"source", "external_id", "title"}:
                raise ValueError("Invalid record format")
            record = Record(**row)
            identity = (record.source, record.external_id)
            if identity in seen and seen[identity] != record:
                raise ValueError("Conflicting duplicate identity")
            seen[identity] = record
        return CollectionSnapshot(obj["name"], tuple(seen.values()))
    except (UnicodeError, json.JSONDecodeError, RecursionError, TypeError):
        raise ValueError("Invalid collection file") from None


class CollectionService:
    """Trusted local operator only. Owner scope is not an authentication system."""
    def __init__(self, engine, owner):
        if not valid_text(owner, 100):
            raise ValueError("Invalid owner")
        if engine.dialect.name not in ("sqlite", "postgresql"):
            raise ValueError("Unsupported database")
        self.engine = engine
        self.owner = owner
        self.insert = sqlite.insert if engine.dialect.name == "sqlite" else postgresql.insert

    def _collection(self, conn, name):
        CollectionSnapshot(name, ())
        conn.execute(self.insert(collections).values(
            id=str(uuid4()), owner=self.owner, name=name
        ).on_conflict_do_nothing(index_elements=["owner", "name"]))
        return conn.scalar(sa.select(collections.c.id).where(
            collections.c.owner == self.owner, collections.c.name == name))

    def create(self, name):
        with self.engine.begin() as conn:
            return self._collection(conn, name)

    def _attach(self, conn, record):
        # Claim the global source mapping atomically; don't overwrite titles.
        # Private records owned by another scope cannot be attached or exposed.
        candidate = str(uuid4())
        conn.execute(records.insert().values(id=candidate, title=record.title, guest_visible=False))
        result = conn.execute(self.insert(sources).values(
            source=record.source, external_id=record.external_id, record_id=candidate
        ).on_conflict_do_nothing(index_elements=["source", "external_id"]).returning(sources.c.record_id))
        uid = result.scalar_one_or_none()
        if uid is None:
            conn.execute(records.delete().where(records.c.id == candidate))
            uid = conn.scalar(sa.select(sources.c.record_id).where(
                sources.c.source == record.source, sources.c.external_id == record.external_id))
            if not self._allowed(conn, uid):
                raise ValueError("Record unavailable")
        conn.execute(self.insert(personal).values(owner=self.owner, record_id=uid)
                     .on_conflict_do_nothing(index_elements=["owner", "record_id"]))
        return uid

    def _allowed(self, conn, uid):
        stmt = sa.select(records.c.id).where(records.c.id == uid, sa.or_(
            records.c.guest_visible.is_(True),
            sa.exists(sa.select(personal.c.record_id).where(
                personal.c.owner == self.owner, personal.c.record_id == records.c.id))))
        return conn.scalar(stmt) is not None

    @staticmethod
    def _selected(snapshot, selected):
        if not isinstance(snapshot, CollectionSnapshot):
            raise ValueError("Invalid import")
        if selected is not None and (
                not isinstance(selected, (tuple, list)) or
                any(type(i) is not int or not 0 <= i < len(snapshot.records) for i in selected)):
            raise ValueError("Invalid selection")
        indices = range(len(snapshot.records)) if selected is None else sorted(set(selected))
        return [snapshot.records[i] for i in indices]

    @classmethod
    def preview(cls, snapshot, *, selected=None):
        batch = cls._selected(snapshot, selected)
        return {"name": snapshot.name, "records": [
            {"source": r.source, "external_id": r.external_id, "title": r.title} for r in batch],
            "saved": False}

    def import_snapshot(self, snapshot, *, selected=None, policy=StoragePolicy.PREVIEW):
        if not isinstance(policy, StoragePolicy):
            raise ValueError("Invalid import")
        if policy == StoragePolicy.PREVIEW:
            return self.preview(snapshot, selected=selected)
        batch = self._selected(snapshot, selected)
        if not batch:
            raise ValueError("Select at least one record")
        with self.engine.begin() as conn:
            cid = self._collection(conn, snapshot.name)
            for record in batch:
                uid = self._attach(conn, record)
                conn.execute(self.insert(collection_items).values(collection_id=cid, record_id=uid)
                             .on_conflict_do_nothing(index_elements=["collection_id", "record_id"]))
        return {"collection_id": cid, "selected": len(batch), "saved": True}

    def lists(self):
        stmt = sa.select(collections.c.id, collections.c.name,
                         sa.func.count(collection_items.c.record_id).label("count")).select_from(
            collections.outerjoin(collection_items)).where(collections.c.owner == self.owner).group_by(
            collections.c.id, collections.c.name).order_by(collections.c.name)
        with self.engine.connect() as conn:
            return [dict(r) for r in conn.execute(stmt).mappings()]

    def items(self, cid):
        stmt = sa.select(records.c.id, records.c.title, sources.c.source, sources.c.external_id).select_from(
            collections.join(collection_items).join(records).join(sources)).where(
            collections.c.id == cid, collections.c.owner == self.owner).order_by(records.c.title, records.c.id)
        with self.engine.connect() as conn:
            return [dict(r) for r in conn.execute(stmt).mappings() if self._allowed(conn, r["id"])]

    def rename(self, cid, name):
        CollectionSnapshot(name, ())
        with self.engine.begin() as conn:
            try:
                result = conn.execute(collections.update().where(
                    collections.c.id == cid, collections.c.owner == self.owner
                ).values(name=name).returning(collections.c.id)).scalar_one_or_none()
            except sa.exc.IntegrityError:
                raise ValueError("Collection name unavailable") from None
            if result is None:
                raise ValueError("Collection unavailable")

    def add(self, cid, uid):
        """Attach an accessible existing record without altering its metadata."""
        with self.engine.begin() as conn:
            target = conn.scalar(sa.select(collections.c.id).where(
                collections.c.id == cid, collections.c.owner == self.owner).with_for_update())
            if target is None or not self._allowed(conn, uid):
                raise ValueError("Collection or record unavailable")
            conn.execute(self.insert(personal).values(owner=self.owner, record_id=uid)
                         .on_conflict_do_nothing(index_elements=["owner", "record_id"]))
            conn.execute(self.insert(collection_items).values(collection_id=cid, record_id=uid)
                         .on_conflict_do_nothing(index_elements=["collection_id", "record_id"]))

    def remove(self, cid, uid):
        with self.engine.begin() as conn:
            exists = conn.scalar(sa.select(collections.c.id).where(
                collections.c.id == cid, collections.c.owner == self.owner))
            if exists is None:
                return False
            return conn.execute(collection_items.delete().where(
                collection_items.c.collection_id == cid, collection_items.c.record_id == uid
            ).returning(collection_items.c.record_id)).scalar_one_or_none() is not None

    def favorite(self, uid, *, enabled=True):
        if type(enabled) is not bool:
            raise ValueError("Invalid favorite state")
        with self.engine.begin() as conn:
            if not self._allowed(conn, uid):
                raise ValueError("Record unavailable")
            if enabled:
                conn.execute(self.insert(favorites).values(owner=self.owner, record_id=uid)
                             .on_conflict_do_nothing(index_elements=["owner", "record_id"]))
            else:
                conn.execute(favorites.delete().where(favorites.c.owner == self.owner, favorites.c.record_id == uid))

    def set_status(self, uid, status):
        if status not in ("planned", "in_progress", "completed", "archived"):
            raise ValueError("Invalid status")
        with self.engine.begin() as conn:
            if not self._allowed(conn, uid):
                raise ValueError("Record unavailable")
            conn.execute(self.insert(record_states).values(owner=self.owner, record_id=uid, status=status)
                         .on_conflict_do_update(index_elements=["owner", "record_id"], set_={"status": status}))

    def library(self, *, query="", favorite_only=False, status=None, limit=None, offset=0, ids=None):
        if not valid_text(query, 200, allow_empty=True) or type(favorite_only) is not bool:
            raise ValueError("Invalid library filters")
        if status is not None and status not in ("planned", "in_progress", "completed", "archived"):
            raise ValueError("Invalid library status")
        if (limit is not None and (type(limit) is not int or not 1 <= limit <= 501)) or type(offset) is not int or not 0 <= offset <= 100000:
            raise ValueError("Invalid library pagination")
        if ids is not None and (not isinstance(ids, (tuple, list)) or not 1 <= len(ids) <= 500 or any(not valid_text(i, 36) for i in ids)):
            raise ValueError("Invalid record selection")
        access = sa.or_(sa.exists(sa.select(personal.c.record_id).where(
            personal.c.owner == self.owner, personal.c.record_id == records.c.id)),
            sa.and_(records.c.guest_visible.is_(True), sa.or_(
                sa.exists(sa.select(favorites.c.record_id).where(favorites.c.owner == self.owner,
                         favorites.c.record_id == records.c.id).correlate(records)),
                sa.exists(sa.select(record_states.c.record_id).where(record_states.c.owner == self.owner,
                         record_states.c.record_id == records.c.id).correlate(records)))))
        stmt = sa.select(records.c.id, records.c.title, sources.c.source, sources.c.external_id,
                         favorites.c.record_id.is_not(None).label("favorite"), record_states.c.status).select_from(
            records.join(sources).outerjoin(favorites, sa.and_(favorites.c.record_id == records.c.id,
            favorites.c.owner == self.owner)).outerjoin(record_states, sa.and_(record_states.c.record_id == records.c.id,
            record_states.c.owner == self.owner))).where(access).order_by(records.c.title, records.c.id)
        if query.strip():
            stmt = stmt.where(sa.or_(records.c.title.icontains(query.strip(), autoescape=True),
                                     sources.c.external_id.icontains(query.strip(), autoescape=True)))
        if favorite_only:
            stmt = stmt.where(favorites.c.record_id.is_not(None))
        if status is not None:
            stmt = stmt.where(record_states.c.status == status)
        if ids is not None:
            stmt = stmt.where(records.c.id.in_(ids))
        if limit is not None:
            stmt = stmt.limit(limit)
        if offset:
            stmt = stmt.offset(offset)
        with self.engine.connect() as conn:
            return [dict(r) for r in conn.execute(stmt).mappings()]

    def note(self, uid):
        with self.engine.connect() as conn:
            if not self._allowed(conn, uid):
                raise ValueError("Record unavailable")
            value = conn.scalar(sa.select(personal.c.note).where(
                personal.c.owner == self.owner, personal.c.record_id == uid))
            return value if value is not None else ""

    def set_note(self, uid, note, *, expected=None):
        """Explicit local edit, isolated per owner; never change source metadata."""
        if not valid_text(note, 10000, allow_empty=True) or (expected is not None and not valid_text(expected, 10000, allow_empty=True)):
            raise ValueError("Invalid note")
        with self.engine.begin() as conn:
            if not self._allowed(conn, uid):
                raise ValueError("Record unavailable")
            conn.execute(self.insert(personal).values(owner=self.owner, record_id=uid, note="")
                         .on_conflict_do_nothing(index_elements=["owner", "record_id"]))
            stmt = personal.update().where(personal.c.owner == self.owner, personal.c.record_id == uid)
            if expected is not None:
                stmt = stmt.where(personal.c.note == expected)
            if conn.execute(stmt.values(note=note).returning(personal.c.record_id)).scalar_one_or_none() is None:
                raise ValueError("Note changed since preview")

    def follow(self, source, external_id, label, *, enabled=True):
        Record(source, external_id, label)
        if len(label) > 200 or type(enabled) is not bool:
            raise ValueError("Invalid follow")
        with self.engine.begin() as conn:
            if enabled:
                conn.execute(self.insert(followings).values(owner=self.owner, source=source,
                    external_id=external_id, label=label).on_conflict_do_nothing(
                    index_elements=["owner", "source", "external_id"]))
            else:
                conn.execute(followings.delete().where(followings.c.owner == self.owner,
                    followings.c.source == source, followings.c.external_id == external_id))

    def follows(self):
        with self.engine.connect() as conn:
            return [dict(r) for r in conn.execute(sa.select(
                followings.c.source, followings.c.external_id, followings.c.label).where(
                followings.c.owner == self.owner).order_by(followings.c.source, followings.c.external_id)).mappings()]
