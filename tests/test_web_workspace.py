import json
from contextlib import contextmanager
from http.server import HTTPServer
from threading import Thread
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from html.parser import HTMLParser

import pytest

from javconnect.__main__ import Handler
from javconnect.sdk import Record, StoragePolicy
from javconnect.web import HTML, CSS, JS
from test_storage import store


@contextmanager
def server_for(store, handler=Handler):
    with HTTPServer(("127.0.0.1", 0), handler) as server:
        server.store = store
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}"
        finally:
            server.shutdown()
            thread.join(timeout=5)


def test_workspace_assets_and_public_boundary(store):
    store.save((Record("fixture", "A", "Public museum"),), policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("fixture", "B", "Private library"),), policy=StoragePolicy.SAVE)
    with server_for(store) as base:
        with urlopen(base, timeout=5) as response:
            assert response.read().decode() == HTML
            assert response.headers["Cache-Control"] == "no-store"
            assert "script-src 'self'" in response.headers["Content-Security-Policy"]
        for asset in ("/app.css", "/app.js"):
            with urlopen(base + asset, timeout=5) as response:
                assert response.status == 200
        with urlopen(base + "/search?scope=local&limit=1", timeout=5) as response:
            data = json.load(response)
        assert data["total"] == 1 and data["records"][0]["external_id"] == "A"
        for route in ("/record?source=fixture&external_id=B&origin=local", "/library", "/accounts"):
            with pytest.raises(HTTPError) as err:
                urlopen(base + route, timeout=5)
            assert err.value.code == 404
        with pytest.raises(HTTPError) as err:
            urlopen(Request(base + "/", headers={"Origin": "https://example.org"}), timeout=5)
        assert err.value.code == 403
        with pytest.raises(HTTPError) as err:
            urlopen(Request(base + "/search", data=b"{}", method="POST"), timeout=5)
        assert err.value.code == 501


def test_navigation_and_accessibility_contract():
    class Document(HTMLParser):
        def __init__(self):
            super().__init__()
            self.ids = []
            self.views = []
        def handle_starttag(self, tag, attrs):
            attrs = dict(attrs)
            if "id" in attrs:
                self.ids.append(attrs["id"])
            if "data-view" in attrs:
                self.views.append(attrs["data-view"])
    doc = Document()
    doc.feed(HTML)
    assert len(doc.ids) == len(set(doc.ids))
    assert set(doc.views) == {"home", "search", "about"}
    assert {"main", "home", "search-view", "about", "detail", "results", "status"} <= set(doc.ids)
    assert "textContent" in JS and "innerHTML" not in JS
    assert "AbortController" in JS
    assert "prefers-color-scheme:dark" in CSS
    assert "@media(max-width:740px)" in CSS
