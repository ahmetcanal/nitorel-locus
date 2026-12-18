import json
import runpy
import socket
import threading
import unittest
import urllib.error

from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
AUTH = runpy.run_path(str(ROOT / "bridge/locus-auth"))
G = AUTH["request"].__globals__

DATA = {
    "grant_type": "refresh_token",
    "client_id": "qa-client",
    "refresh_token": "synthetic-token"
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        self.server.requests.append(self.path)
        self.rfile.read(int(self.headers.get("Content-Length", 0)))

        if self.server.mode == "redirect":
            self.send_response(307)
            self.send_header("Location", "/unexpected")
            self.end_headers()
        elif self.server.mode == "disconnect":
            self.connection.shutdown(socket.SHUT_RDWR)
            self.connection.close()
        else:
            body = json.dumps({
                "access_token": "new-access",
                "refresh_token": "new-refresh",
                "expires_in": 3600
            }).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)


class TransportTests(unittest.TestCase):
    def setUp(self):
        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        self.server.requests = []
        self.server.mode = "success"

        self.thread = threading.Thread(
            target=self.server.serve_forever,
            daemon=True
        )
        self.thread.start()
        self.addCleanup(self.stop_server)

        self.base = (
            f"http://127.0.0.1:{self.server.server_port}"
        )

    def stop_server(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)

    def request(self, base=None):
        with patch.dict(G, {"BASE": base or self.base}):
            return AUTH["request"]("token", DATA, form=True)

    def test_successful_exchange(self):
        result = self.request()
        self.assertEqual(result["refresh_token"], "new-refresh")
        self.assertEqual(self.server.requests, ["/token"])

    def test_redirect_not_followed(self):
        self.server.mode = "redirect"

        with self.assertRaises(urllib.error.HTTPError) as raised:
            self.request()

        raised.exception.close()
        self.assertEqual(raised.exception.code, 307)
        self.assertEqual(self.server.requests, ["/token"])

    def test_connection_refused(self):
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]

            with self.assertRaises(urllib.error.URLError) as raised:
                self.request(f"http://127.0.0.1:{port}")

        self.assertTrue(
            AUTH["connection_not_established"](raised.exception)
        )

    def test_disconnect_is_ambiguous(self):
        self.server.mode = "disconnect"

        with self.assertRaises(OSError) as raised:
            self.request()

        self.assertFalse(
            AUTH["connection_not_established"](raised.exception)
        )
        self.assertEqual(self.server.requests, ["/token"])


if __name__ == "__main__":
    unittest.main()
