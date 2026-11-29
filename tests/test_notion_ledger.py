import json
import time
from uuid import uuid4

import pytest
import sqlalchemy as sa

from javconnect.accounts import AccountService
from javconnect.collections import CollectionService
from javconnect.notion_ledger import DeliveryLedger
from javconnect.sdk import AccountGrant, CollectionSnapshot, Record, StoragePolicy
from javconnect.storage import notion_deliveries, notion_delivery_items
from test_storage import store


def setup(store):
    owner = "owner"
    library = CollectionService(store.engine, owner)
    library.import_snapshot(CollectionSnapshot("Museum", (
        Record("fixture", "A", "Museum example"),
        Record("fixture", "B", "Library example"),
    )), policy=StoragePolicy.SAVE)
    ids = [row["id"] for row in library.library()]
    service = AccountService(store.engine, b"x" * 32)
    grant = AccountGrant("notion", str(uuid4()), int(time.time()) + 1000,
                         b'{"access_token":"synthetic","refresh_token":"synthetic"}')
    account = service.connect(owner, grant)
    return DeliveryLedger(store.engine, owner), service, account, ids, str(uuid4())


def test_receipt_and_exact_batch_dedup(store):
    ledger, service, account, ids, parent = setup(store)
    page = str(uuid4())
    calls = []
    def sender(grant, payload):
        calls.append(payload)
        return {"status": "created", "page_id": page}
    first = ledger.send(service, account, ids, parent, sender=sender)
    second = ledger.send(service, account, list(reversed(ids)), parent, sender=sender)
    assert first == second
    assert len(calls) == 1
    assert first["status"] == "created" and first["page_id"] == page
    assert sorted(first["record_ids"]) == sorted(ids)
    assert ledger.history(account_id=account)[0]["id"] == first["id"]
    assert DeliveryLedger(store.engine, "other").history() == []
    with pytest.raises(ValueError):
        DeliveryLedger(store.engine, "other").detail(first["id"])
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(notion_deliveries)) == 1
        assert conn.scalar(sa.select(sa.func.count()).select_from(notion_delivery_items)) == 2
    assert "synthetic" not in json.dumps(first)
    assert "Museum example" not in json.dumps(first)


def test_uncertain_delivery_never_resends(store):
    ledger, service, account, ids, parent = setup(store)
    calls = []
    def sender(grant, payload):
        calls.append(payload)
        raise OSError("synthetic ambiguous failure")
    with pytest.raises(ValueError, match="unconfirmed"):
        ledger.send(service, account, ids, parent, sender=sender)
    receipt = ledger.history()[0]
    assert receipt["status"] == "uncertain"
    assert ledger.send(service, account, ids, parent, sender=sender)["status"] == "uncertain"
    assert len(calls) == 1
    assert ledger.reconcile(service, receipt["id"], finder=lambda g,p: {"status": "not_found"})["status"] == "uncertain"
    page = str(uuid4())
    result = ledger.reconcile(service, receipt["id"], finder=lambda g,p: {"status":"existing", "page_id":page})
    assert result["status"] == "existing" and result["page_id"] == page
    assert len(calls) == 1


def test_reconcile_changed_local_data_refuses_lookup(store):
    ledger, service, account, ids, parent = setup(store)
    def fail(grant, payload):
        raise OSError("fixture")
    with pytest.raises(ValueError):
        ledger.send(service, account, ids, parent, sender=fail)
    receipt = ledger.history()[0]
    CollectionService(store.engine, "owner").set_status(ids[0], "completed")
    def unexpected(*args):
        pytest.fail("Changed payload must not be looked up")
    with pytest.raises(ValueError, match="changed"):
        ledger.reconcile(service, receipt["id"], finder=unexpected)
