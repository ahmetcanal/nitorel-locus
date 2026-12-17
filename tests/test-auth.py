import io
import json
import runpy
import unittest
import urllib.error

from pathlib import Path
from contextlib import redirect_stdout
from unittest.mock import patch, Mock

ROOT = Path(__file__).resolve().parents[1]
AUTH = runpy.run_path(str(ROOT / "bridge/locus-auth"))
G = AUTH["logout"].__globals__


class AuthLifecycleTests(unittest.TestCase):

    def setUp(self):
        self.value = {
            "client_id": AUTH["CLIENT_ID"],
            "access_token": "mock-access",
            "refresh_token": "mock-refresh",
            "expires_at": 9999999999,
            "sub": "qa-user"
        }

        self.request = Mock(return_value={})
        self.clear = Mock(side_effect=self.clear_value)

        self.patcher = patch.dict(G, {
            "load": lambda: self.value,
            "save": self.save_value,
            "clear": self.clear,
            "request": self.request
        })

        self.patcher.start()
        self.addCleanup(self.patcher.stop)

        self.output = redirect_stdout(io.StringIO())
        self.output.__enter__()
        self.addCleanup(self.output.__exit__, None, None, None)

    def save_value(self, value):
        self.value = dict(value)

    def clear_value(self):
        self.value = None

    def test_normal_logout(self):
        AUTH["logout"]()

        self.assertIsNone(self.value)
        self.request.assert_called_once()

        args = self.request.call_args.args
        self.assertEqual(args[0], "revoke")
        self.assertEqual(
            args[1]["token_type_hint"],
            "refresh_token"
        )

    def test_network_failure(self):
        self.request.side_effect = TimeoutError()

        with self.assertRaises(TimeoutError):
            AUTH["logout"]()

        self.assertEqual(
            self.value["logout_state"], "pending"
        )
        self.clear.assert_not_called()

        with self.assertRaises(AUTH["LogoutPending"]):
            AUTH["logout"]()

        self.request.assert_called_once()

    def test_server_failure(self):
        self.request.side_effect = urllib.error.HTTPError(
            "https://example.com/revoke",
            500, "QA", {}, None
        )

        with self.assertRaises(urllib.error.HTTPError):
            AUTH["logout"]()

        self.assertEqual(
            self.value["logout_state"], "pending"
        )
        self.clear.assert_not_called()

    def test_pending_blocks_refresh(self):
        self.value["logout_state"] = "pending"

        with self.assertRaises(AUTH["LogoutPending"]):
            AUTH["refresh"](self.value)

        self.request.assert_not_called()

    def test_pending_blocks_status(self):
        self.value["logout_state"] = "pending"

        with self.assertRaises(AUTH["LogoutPending"]):
            AUTH["status"]()

        self.request.assert_not_called()

    def test_pending_blocks_login(self):
        self.value["logout_state"] = "pending"

        with self.assertRaises(AUTH["LogoutPending"]):
            AUTH["login"]()

        self.request.assert_not_called()

    def test_revoked_cleanup_retry(self):
        self.value["logout_state"] = "revoked"

        AUTH["logout"]()

        self.assertIsNone(self.value)
        self.request.assert_not_called()

    def test_explicit_local_discard(self):
        self.value["logout_state"] = "pending"

        AUTH["discard_session"]()

        self.assertIsNone(self.value)
        self.request.assert_not_called()

    def test_active_discard_rejected(self):
        with self.assertRaises(RuntimeError):
            AUTH["discard_session"]()

        self.clear.assert_not_called()

    def test_repeated_signed_out(self):
        self.value = None

        AUTH["logout"]()
        AUTH["logout"]()

        self.request.assert_not_called()

    def test_persistence_failure_blocks_revoke(self):
        with patch.dict(G, {"save": Mock()}):
            with self.assertRaises(RuntimeError):
                AUTH["logout"]()

        self.request.assert_not_called()

    def test_choose_auth_browser_prefers_standalone_when_surf_is_default(self):
        with patch.dict(G, {
            "default_browser_is_surf": lambda: True,
            "os": Mock(environ={}),
            "shutil": Mock(which=lambda b: "/usr/bin/chromium" if b == "chromium" else None),
        }):
            self.assertEqual(AUTH["choose_auth_browser"](), ["/usr/bin/chromium"])

    def test_choose_auth_browser_respects_env_override(self):
        with patch.dict(G, {
            "default_browser_is_surf": lambda: False,
            "os": Mock(environ={"LOCUS_AUTH_BROWSER": "firefox"}),
            "shutil": Mock(which=lambda b: "/usr/bin/firefox" if b == "firefox" else None),
        }):
            self.assertEqual(AUTH["choose_auth_browser"](), ["/usr/bin/firefox"])

    def test_choose_auth_browser_uses_xdg_open_otherwise(self):
        with patch.dict(G, {
            "default_browser_is_surf": lambda: False,
            "os": Mock(environ={}),
            "shutil": Mock(which=lambda b: None),
        }):
            self.assertEqual(AUTH["choose_auth_browser"](), ["xdg-open"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
