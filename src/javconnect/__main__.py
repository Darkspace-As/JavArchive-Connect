"""Loopback-only development health service."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer

from javconnect import __version__


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        ok = self.path == "/health"
        data = json.dumps(
            {"status": "ok", "version": __version__} if ok else {"error": "not found"}
        ).encode()
        self.send_response(200 if ok else 404)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, format, *args):
        pass


def main():
    with HTTPServer(("127.0.0.1", 8765), Handler) as server:
        print("Development health: http://127.0.0.1:8765/health", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
