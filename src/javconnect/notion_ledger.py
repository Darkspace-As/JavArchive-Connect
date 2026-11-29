"""Private delivery receipts for explicitly selected, authorized non-explicit metadata.

Batch-to-page associations, not remote record editing. No stored payload or token.
"""
import hashlib
import json
import time
from uuid import UUID

import sqlalchemy as sa
from sqlalchemy.dialects import sqlite, postgresql

from javconnect.exporting import select_records
from javconnect.notion_sync import plan, sync_pages, find_delivery
from javconnect.storage import accounts, notion_deliveries as deliveries, notion_delivery_items as items
from javconnect.sdk import valid_text


def payload_digest(payload):
    return hashlib.sha256(json.dumps(payload, sort_keys=True, ensure_ascii=False,
                                     separators=(",", ":")).encode()).hexdigest()


class DeliveryLedger:
    def __init__(self, engine, owner):
        if not valid_text(owner, 100) or engine.dialect.name not in ("sqlite", "postgresql"):
            raise ValueError("Invalid ledger")
        self.engine, self.owner = engine, owner
        self.insert = sqlite.insert if engine.dialect.name == "sqlite" else postgresql.insert

    def _scope(self, account_id=None):
        cond = sa.and_(accounts.c.owner == self.owner, accounts.c.provider == "notion")
        return sa.and_(cond, accounts.c.id == account_id) if account_id else cond

    def history(self, *, account_id=None, limit=100, offset=0):
        if type(limit) is not int or not 1 <= limit <= 500 or type(offset) is not int or not 0 <= offset <= 100000:
            raise ValueError("Invalid pagination")
        stmt = sa.select(deliveries).select_from(deliveries.join(accounts)).where(
            self._scope(account_id)).order_by(deliveries.c.created_at.desc(), deliveries.c.id).limit(limit).offset(offset)
        with self.engine.connect() as conn:
            return [dict(row) for row in conn.execute(stmt).mappings()]

    def detail(self, delivery_id):
        with self.engine.connect() as conn:
            row = conn.execute(sa.select(deliveries).select_from(deliveries.join(accounts)).where(
                self._scope(), deliveries.c.id == delivery_id)).mappings().first()
            if row is None:
                raise ValueError("Delivery unavailable")
            ids = conn.execute(sa.select(items.c.record_id).where(items.c.delivery_id == delivery_id)
                               .order_by(items.c.record_id)).scalars().all()
            return dict(row) | {"record_ids": list(ids)}

    def send(self, service, account_id, record_ids, parent_id, template="reference", *, sender=sync_pages, expected_digest=None):
        """Claim each exact local batch once before invoking remote I/O.

        A pending/uncertain delivery is never automatically re-sent, even
        after a crash. Existing/created are historical receipts, not live verification.
        """
        account_id = str(UUID(account_id))
        grant = service.grant(self.owner, account_id)
        if grant.provider != "notion":
            raise ValueError("Notion authorization required")
        rows = select_records(self.engine, self.owner, ids=record_ids)
        payload = plan(rows, parent_id, template)
        parent = payload["parent"]["page_id"]
        digest = payload_digest(payload)
        if expected_digest is not None and digest != expected_digest:
            raise ValueError("Local records changed since preview")
        ids = sorted(row["id"] for row in rows)
        uid = hashlib.sha256(json.dumps([account_id, parent, digest, ids],
                                        separators=(",", ":")).encode()).hexdigest()
        now = int(time.time())
        with self.engine.begin() as conn:
            allowed = conn.scalar(sa.select(accounts.c.id).where(self._scope(account_id)))
            if allowed is None:
                raise ValueError("Account unavailable")
            claimed = conn.execute(self.insert(deliveries).values(
                id=uid, account_id=account_id, parent_id=parent, digest=digest, template=template,
                status="pending", created_at=now, updated_at=now
            ).on_conflict_do_nothing(index_elements=["id"]).returning(deliveries.c.id)).scalar_one_or_none()
            if claimed:
                conn.execute(items.insert(), [{"delivery_id": uid, "record_id": rid} for rid in ids])
        if not claimed:
            return self.detail(uid)
        try:
            # Re-read authorization to avoid using a previously disconnected grant.
            grant = service.grant(self.owner, account_id)
            result = sender(grant, payload)
            status = result["status"]
            if status not in ("created", "existing"):
                raise ValueError("Unconfirmed remote result")
            page_id = str(UUID(result["page_id"]))
            self._finish(uid, status, page_id)
        except Exception:
            self._finish(uid, "uncertain", None)
            raise ValueError(f"Delivery unconfirmed; inspect history for {uid}") from None
        return self.detail(uid)

    def _finish(self, uid, status, page_id):
        with self.engine.begin() as conn:
            allowed = sa.select(accounts.c.id).where(self._scope())
            conn.execute(deliveries.update().where(
                deliveries.c.id == uid, deliveries.c.account_id.in_(allowed),
                deliveries.c.status.in_(("pending", "uncertain"))
            ).values(status=status, page_id=page_id, updated_at=int(time.time())))

    def reconcile(self, service, uid, *, finder=find_delivery):
        """Explicitly persist a read-only remote lookup; never issue a remote write."""
        row = self.detail(uid)
        if row["status"] not in ("pending", "uncertain"):
            return row
        rows = select_records(self.engine, self.owner, ids=row["record_ids"])
        payload = plan(rows, row["parent_id"], row["template"])
        digest = payload_digest(payload)
        if digest != row["digest"]:
            raise ValueError("Local records changed; inspect original delivery manually")
        grant = service.grant(self.owner, row["account_id"])
        result = finder(grant, payload)
        if result["status"] == "existing":
            self._finish(uid, "existing", str(UUID(result["page_id"])))
        elif result["status"] != "not_found":
            raise ValueError("Invalid lookup result")
        return self.detail(uid)
