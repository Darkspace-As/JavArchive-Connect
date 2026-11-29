import json
from http.server import HTTPServer
from threading import Thread
from urllib.error import HTTPError
from urllib.request import Request, urlopen

import pytest
import sqlalchemy as sa

from javconnect.__main__ import Handler
from javconnect.sdk import Record, StoragePolicy
from javconnect.storage import Store, migrate


def test_guest_without_account(tmp_path):
    engine = sa.create_engine(f"sqlite:///{tmp_path / 'guest.sqlite'}")
    store = Store(engine)
    migrate(engine)
    store.save((Record("fixture", "public", "Public demo"),),
               policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("fixture", "private", "Private demo"),), policy=StoragePolicy.SAVE)
    with HTTPServer(("127.0.0.1", 0), Handler) as server:
        server.store = store
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            base = f"http://127.0.0.1:{server.server_port}"
            with urlopen(base + "/catalog", timeout=5) as response:
                assert [r["external_id"] for r in json.load(response)["records"]] == ["public"]
                assert response.headers["Cache-Control"] == "no-store"
            with urlopen(base + "/catalog?q=Private", timeout=5) as response:
                assert json.load(response)["records"] == []
            for request, code in [
                (Request(base + "/catalog?limit=101"), 400),
                (Request(base + "/catalog", headers={"Origin": "https://example.test"}), 403),
                (Request(base + "/catalog", headers={"Host": "example.test"}), 403),
            ]:
                with pytest.raises(HTTPError) as error:
                    urlopen(request, timeout=5)
                assert error.value.code == code
        finally:
            server.shutdown()
            thread.join(timeout=5)
            engine.dispose()
