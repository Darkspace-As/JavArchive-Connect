import json
from http.server import HTTPServer
from threading import Thread
from urllib.request import urlopen
from urllib.error import HTTPError

import pytest

from javconnect.__main__ import Handler
from javconnect import __version__


def test_health():
    with HTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            base = f"http://127.0.0.1:{server.server_port}"
            with urlopen(base + "/health", timeout=5) as response:
                assert json.load(response) == {"status": "ok", "version": __version__}
                assert response.headers["Cache-Control"] == "no-store"
            with pytest.raises(HTTPError) as error:
                urlopen(base + "/missing", timeout=5)
            assert error.value.code == 404
        finally:
            server.shutdown()
            thread.join(timeout=5)
