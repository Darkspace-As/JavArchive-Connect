import os

import pytest
import sqlalchemy as sa

from javconnect.sdk import Record, StoragePolicy
from javconnect.storage import Store, migrate, records, sources, personal


@pytest.fixture
def store(tmp_path):
    url = os.getenv("JAVCONNECT_TEST_DATABASE_URL")
    if url:
        parsed = sa.make_url(url)
        if not parsed.database or not parsed.database.endswith("_test"):
            pytest.fail("Disposable test database required")
        # Separate random schema per test, avoiding shared or existing tables.
        from uuid import uuid4
        schema = "test_" + uuid4().hex
        admin = sa.create_engine(url)
        with admin.begin() as conn:
            conn.exec_driver_sql(f'CREATE SCHEMA "{schema}"')
        engine = sa.create_engine(url, connect_args={"options": f"-csearch_path={schema}"})
    else:
        engine = sa.create_engine(f"sqlite:///{tmp_path / 'test.sqlite'}")
    store = Store(engine)
    try:
        migrate(engine)
        yield store
    finally:
        engine.dispose()
        if url:
            with admin.begin() as conn:
                conn.exec_driver_sql(f'DROP SCHEMA "{schema}" CASCADE')
            admin.dispose()


def test_preview_and_visibility(store):
    item = Record("fixture", "001", "Private example")
    assert store.save((item,)) == (item,)
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 0
    store.save((item,), policy=StoragePolicy.SAVE)
    store.save((Record("fixture", "002", "Public example"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    assert [r["external_id"] for r in store.guest_page()] == ["002"]
    assert store.guest_page(query="Private") == []
    assert store.guest_page(query="PUBLIC")[0]["external_id"] == "002"


def test_dedup_no_overwrite(store):
    item = Record("fixture", "001", "Original")
    store.save((item,), policy=StoragePolicy.SAVE)
    store.save((Record("fixture", "001", "Changed"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("other", "001", "Different source"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 2
        assert conn.scalar(sa.select(sa.func.count()).select_from(sources)) == 2
        assert conn.scalar(sa.select(records.c.title).where(records.c.guest_visible.is_(False))) == "Original"
    assert len(store.guest_page()) == 1


def test_personal_isolation_and_migration(store):
    store.save((Record("fixture", "001", "Example"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    row = store.guest_page()[0]
    with store.engine.begin() as conn:
        conn.execute(personal.insert().values(owner="local-owner", record_id=row["id"], note="private note"))
    migrate(store.engine)
    assert "note" not in store.guest_page()[0]
    assert "owner" not in store.guest_page()[0]
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(personal.c.note)) == "private note"


def test_guest_pagination_and_literal_wildcards(store):
    store.save((Record("fixture", "1", "A_100%"), Record("fixture", "2", "B")),
               policy=StoragePolicy.SAVE, guest_visible=True)
    assert len(store.guest_page(query="%")) == 1
    assert len(store.guest_page(query="_")) == 1
    assert len(store.guest_page(limit=1, offset=1)) == 1
    with pytest.raises(ValueError):
        store.guest_page(limit=101)
    with pytest.raises(ValueError):
        store.guest_page(offset=-1)
    with pytest.raises(ValueError):
        store.save((), policy="save")
