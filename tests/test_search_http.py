import json
from http.server import HTTPServer
from threading import Thread
from urllib.error import HTTPError
from urllib.request import urlopen

import pytest

from javconnect.__main__ import Handler
from javconnect.sdk import Record, StoragePolicy
from test_storage import store


def test_guest_ui_and_search_http(store):
    store.save((Record("fixture", "public", "Synthetic catalog"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    with HTTPServer(("127.0.0.1", 0), Handler) as server:
        server.store = store
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            base = f"http://127.0.0.1:{server.server_port}"
            with urlopen(base + "/", timeout=5) as response:
                assert "游客模式" in response.read().decode()
                assert "frame-ancestors 'none'" in response.headers["Content-Security-Policy"]
            with urlopen(base + "/app.js", timeout=5) as response:
                assert b"textContent" in response.read()
            with urlopen(base + "/search?q=Synthetic", timeout=5) as response:
                assert json.load(response)["total"] == 1
            with urlopen(base + "/record?source=fixture&external_id=public&origin=local", timeout=5) as response:
                assert json.load(response)["title"] == "Synthetic catalog"
            for path, code in [("/search?scope=demo", 400), ("/search?q=a&q=b", 400),
                               ("/record?source=fixture&external_id=missing&origin=local", 404)]:
                with pytest.raises(HTTPError) as error:
                    urlopen(base + path, timeout=5)
                assert error.value.code == code
        finally:
            server.shutdown()
            thread.join(timeout=5)
