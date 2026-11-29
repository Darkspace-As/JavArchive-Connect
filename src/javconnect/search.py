"""Read-only local catalog and opt-in synthetic examples. No network access."""
from dataclasses import asdict

from javconnect.sdk import Record, SearchQuery

DEMO = (
    Record("fixture", "DEMO-001", "Synthetic museum catalog example"),
    Record("fixture", "DEMO-002", "Synthetic botanical archive example"),
    Record("fixture", "DEMO-003", "Synthetic library catalog example"),
)


class DemoProvider:
    def search(self, query: SearchQuery) -> tuple[Record, ...]:
        q = query.query.strip().casefold()
        matches = tuple(r for r in DEMO if q in r.title.casefold() or q in r.external_id.casefold())
        return matches[query.offset:query.offset + query.limit]


class SearchService:
    def __init__(self, store, *, demo=False, cache=None):
        self.store = store
        self.demo = demo
        self.cache = cache

    def search(self, query: SearchQuery):
        if query.scope == "demo" and not self.demo:
            raise ValueError("Demo source disabled")
        total, rows = (0, [])
        if query.scope in ("local", "all"):
            total, rows = self.store.guest_search(query=query.query, limit=query.limit, offset=query.offset)
        extras = []
        if self.demo and query.scope in ("all", "demo"):
            key = query.query.strip().casefold()
            matches = self.cache.get(key) if self.cache is not None else None
            if matches is None:
                matches = DemoProvider().search(SearchQuery(query.query, "demo", 100))
                if self.cache is not None:
                    self.cache.put(key, matches)
            for item in matches:
                visible = self.store.guest_find(item.source, item.external_id)
                if query.scope == "all" and visible:
                    continue
                extras.append({**asdict(item), "origin": "demo",
                               "saved_visible": visible is not None})
        start = max(0, query.offset - total)
        result = [{**row, "origin": "local", "saved_visible": True} for row in rows]
        result.extend(extras[start:start + query.limit - len(result)])
        count = total + len(extras)
        return {"records": result, "total": count, "limit": query.limit,
                "offset": query.offset, "has_more": query.offset + len(result) < count,
                "demo_enabled": self.demo}

    def detail(self, source, external_id, origin):
        Record(source, external_id, "validation")
        if origin == "local":
            row = self.store.guest_find(source, external_id)
            return {**row, "origin": "local", "saved_visible": True} if row else None
        if origin == "demo" and self.demo:
            for item in DEMO:
                if (item.source, item.external_id) == (source, external_id):
                    return {**asdict(item), "origin": "demo",
                            "saved_visible": self.store.guest_find(source, external_id) is not None}
        return None
