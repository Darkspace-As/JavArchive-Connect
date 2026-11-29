"""Offline snapshot comparison and explicitly approved private title changes."""
import hashlib
import json
import time

import sqlalchemy as sa
from sqlalchemy.dialects import sqlite, postgresql

from javconnect.sdk import CollectionSnapshot, Record
from javconnect.storage import records, sources, personal, sync_changes


class SyncService:
    """Trusted local operator scope only; not server authentication."""
    def __init__(self, engine, owner, *, clock=time.time):
        if not isinstance(owner, str) or not owner.strip() or len(owner) > 100:
            raise ValueError("Invalid owner")
        if engine.dialect.name not in ("sqlite", "postgresql"):
            raise ValueError("Unsupported database")
        self.engine, self.owner, self.clock = engine, owner, clock
        self.insert = sqlite.insert if engine.dialect.name == "sqlite" else postgresql.insert

    def _private_owned(self):
        return sa.and_(records.c.guest_visible.is_(False),
            sa.exists(sa.select(personal.c.record_id).where(
                personal.c.record_id == records.c.id, personal.c.owner == self.owner)),
            ~sa.exists(sa.select(personal.c.record_id).where(
                personal.c.record_id == records.c.id, personal.c.owner != self.owner)))

    def compare(self, snapshot, *, stage=False):
        if not isinstance(snapshot, CollectionSnapshot) or type(stage) is not bool:
            raise ValueError("Invalid sync request")
        seen = set()
        changes = []
        with self.engine.begin() as conn:
            for item in snapshot.records:
                identity = (item.source, item.external_id)
                if identity in seen:
                    raise ValueError("Duplicate snapshot identity")
                seen.add(identity)
                row = conn.execute(sa.select(records).select_from(records.join(sources)).where(
                    sources.c.source == item.source, sources.c.external_id == item.external_id,
                    self._private_owned())).mappings().first()
                if row is None:
                    # Do not disclose whether another owner has the record.
                    changes.append({"source": item.source, "external_id": item.external_id,
                                    "status": "unavailable"})
                    continue
                if row["title"] == item.title:
                    continue
                cid = hashlib.sha256(json.dumps([self.owner, row["id"], row["revision"],
                    row["title"], item.title], ensure_ascii=False).encode()).hexdigest()
                change = dict(id=cid, owner=self.owner, record_id=row["id"],
                    base_revision=row["revision"], old_title=row["title"], new_title=item.title,
                    status="pending", created_at=int(self.clock()))
                if stage and not row["title_locked"]:
                    conn.execute(self.insert(sync_changes).values(**change)
                                 .on_conflict_do_nothing(index_elements=["id"]))
                prior = conn.execute(sa.select(sync_changes.c.status).where(
                    sync_changes.c.id == cid, sync_changes.c.owner == self.owner)).scalar_one_or_none()
                changes.append({**change, "status": prior or ("locked" if row["title_locked"] else "proposed"),
                                "title_locked": row["title_locked"]})
        return {"staged": stage, "changes": changes}

    def history(self, *, limit=100, offset=0):
        if type(limit) is not int or not 1 <= limit <= 500 or type(offset) is not int or not 0 <= offset <= 100000:
            raise ValueError("Invalid pagination")
        with self.engine.connect() as conn:
            return [dict(row) for row in conn.execute(sa.select(sync_changes).where(
                sync_changes.c.owner == self.owner).order_by(sync_changes.c.created_at.desc(),
                sync_changes.c.id).limit(limit).offset(offset)).mappings()]

    def resolve(self, cid, decision):
        if decision not in ("accept", "ignore"):
            raise ValueError("Invalid decision")
        with self.engine.begin() as conn:
            # Atomic claim prevents two competing resolutions.
            row = conn.execute(sync_changes.update().where(
                sync_changes.c.id == cid, sync_changes.c.owner == self.owner,
                sync_changes.c.status == "pending").values(status="ignored",
                resolved_at=int(self.clock())).returning(*sync_changes.c)).mappings().first()
            if row is None:
                raise ValueError("Pending change unavailable")
            status = "ignored"
            if decision == "accept":
                current = conn.execute(records.update().where(
                    records.c.id == row["record_id"], self._private_owned(),
                    records.c.title_locked.is_(False), records.c.title == row["old_title"],
                    records.c.revision == row["base_revision"]).values(
                    title=row["new_title"], revision=records.c.revision + 1
                ).returning(records.c.id)).scalar_one_or_none()
                status = "accepted" if current is not None else "stale"
                conn.execute(sync_changes.update().where(sync_changes.c.id == cid).values(status=status))
            return status

    def edit_title(self, uid, title):
        Record("local", "validation", title)
        with self.engine.begin() as conn:
            result = conn.execute(records.update().where(
                records.c.id == uid, self._private_owned()).values(
                title=title, title_locked=True, revision=records.c.revision + 1
            ).returning(records.c.id)).scalar_one_or_none()
            if result is None:
                raise ValueError("Record unavailable")

    def unlock_title(self, uid):
        with self.engine.begin() as conn:
            result = conn.execute(records.update().where(
                records.c.id == uid, self._private_owned()).values(
                title_locked=False, revision=records.c.revision + 1
            ).returning(records.c.id)).scalar_one_or_none()
            if result is None:
                raise ValueError("Record unavailable")
