import pytest
import sqlalchemy as sa
from javconnect.storage import records
from javconnect.sdk import Record, SearchQuery, StoragePolicy
from javconnect.search import SearchService
from test_storage import store


def test_search_preview_and_private_identity(store):
    store.save((Record("fixture", "DEMO-001", "Visible local museum"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("fixture", "DEMO-002", "Private botanical note"),),
               policy=StoragePolicy.SAVE)
    service = SearchService(store, demo=True)
    result = service.search(SearchQuery(scope="all", limit=1))
    assert result["total"] == 3
    assert result["records"][0]["origin"] == "local"
    assert result["has_more"]
    second = service.search(SearchQuery(scope="all", limit=1, offset=1))
    assert second["records"][0]["external_id"] == "DEMO-002"
    assert not second["records"][0]["saved_visible"]
    assert service.detail("fixture", "DEMO-002", "local") is None
    assert service.detail("fixture", "DEMO-002", "demo")["title"] == "Synthetic botanical archive example"
    assert service.search(SearchQuery("Private", "all"))["total"] == 0
    assert len(store.guest_page()) == 1
    with store.engine.connect() as conn:
        assert conn.scalar(sa.select(sa.func.count()).select_from(records)) == 2
    assert SearchService(store).search(SearchQuery(scope="all"))["total"] == 1
    with pytest.raises(ValueError):
        SearchService(store).search(SearchQuery(scope="demo"))


@pytest.mark.parametrize("kwargs", [{"query": "x"*201}, {"limit": 101}, {"offset": -1}, {"scope": "unknown"}])
def test_query_bounds(kwargs):
    with pytest.raises(ValueError):
        SearchQuery(**kwargs)
