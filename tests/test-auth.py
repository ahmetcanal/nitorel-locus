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
        import os
        import tempfile

        state = tempfile.TemporaryDirectory()
        self.addCleanup(state.cleanup)

        env = patch.dict(os.environ, {
            "XDG_STATE_HOME": state.name
        })
        env.start()
        self.addCleanup(env.stop)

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

    def test_agent_authorization_opt_in_preserves_base_scopes(self):
        old = dict(self.value)
        expected = AUTH["SCOPES"].split() + list(AUTH["AGENT_READ_SCOPES"])
        grant = Mock(return_value={
            "access_token": "agent-access", "refresh_token": "agent-refresh",
            "scope": " ".join(expected), "expires_in": 3600
        })
        self.request.return_value = {"sub": "qa-user"}
        with patch.dict(G, {"request_authorization": grant}):
            AUTH["authorize_agents"]()
        grant.assert_called_once_with(" ".join(expected), consent=True)
        self.assertEqual(set(expected)-set(AUTH["SCOPES"].split()),
                         {"marks:projects:read", "marks:writings:read", "memory:read"})
        self.request.assert_called_once_with("userinfo", token="agent-access")
        self.assertEqual(self.value["sub"], old["sub"])
        self.assertEqual(self.value["access_token"], "agent-access")
        self.clear.assert_not_called()

    def test_agent_authorization_account_mismatch_preserves_session(self):
        old = dict(self.value)
        self.request.return_value = {"sub": "other-user"}
        with patch.dict(G, {"request_authorization": Mock(return_value={
            "access_token": "next-access", "refresh_token": "next-refresh"
        })}):
            with self.assertRaises(RuntimeError):
                AUTH["authorize_agents"]()
        self.assertEqual(self.value, old)
        self.clear.assert_not_called()

    def test_agent_authorization_partial_scope_preserves_session(self):
        old = dict(self.value)
        with patch.dict(G, {"request_authorization": Mock(return_value={
            "access_token": "next-access", "refresh_token": "next-refresh",
            "scope": AUTH["SCOPES"]
        })}):
            with self.assertRaises(RuntimeError):
                AUTH["authorize_agents"]()
        self.assertEqual(self.value, old)
        self.request.assert_not_called()

    def test_agent_authorization_unrequested_scope_preserves_session(self):
        old = dict(self.value)
        expanded = AUTH["SCOPES"] + " " + " ".join(AUTH["AGENT_READ_SCOPES"]) + " memory:write"
        with patch.dict(G, {"request_authorization": Mock(return_value={
            "access_token": "next-access", "refresh_token": "next-refresh", "scope": expanded
        })}):
            with self.assertRaises(RuntimeError):
                AUTH["authorize_agents"]()
        self.assertEqual(self.value, old)
        self.request.assert_not_called()

    def test_agent_authorization_missing_refresh_preserves_session(self):
        old = dict(self.value)
        with patch.dict(G, {"request_authorization": Mock(return_value={"access_token": "next"})}):
            with self.assertRaises(RuntimeError):
                AUTH["authorize_agents"]()
        self.assertEqual(self.value, old)
        self.request.assert_not_called()

    def test_agent_authorization_cancel_preserves_session(self):
        old = dict(self.value)
        with patch.dict(G, {"request_authorization": Mock(side_effect=RuntimeError("Cancelled"))}):
            with self.assertRaises(RuntimeError):
                AUTH["authorize_agents"]()
        self.assertEqual(self.value, old)
        self.clear.assert_not_called()

    def test_agent_authorization_pending_blocks_before_browser(self):
        self.value["verification_pending"] = True
        grant=Mock()
        with patch.dict(G, {"request_authorization": grant}):
            with self.assertRaises(AUTH["ReauthRequired"]):
                AUTH["authorize_agents"]()
        grant.assert_not_called()

    def test_refresh_rotation(self):
        self.request.return_value = {
            "access_token": "new-access",
            "refresh_token": "new-refresh",
            "expires_in": 3600
        }
        result = AUTH["refresh"](self.value)
        self.assertEqual(result["access_token"], "new-access")
        self.assertEqual(result["refresh_token"], "new-refresh")
        self.assertEqual(result["sub"], "qa-user")
        self.assertEqual(result, self.value)
        self.request.assert_called_once()

    def test_refresh_without_rotation(self):
        self.request.return_value = {
            "access_token": "new-access",
            "expires_in": 3600
        }
        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)
        self.assertTrue(self.value["refresh_pending"])
        self.assertTrue(self.value["reauth_required"])

    def test_refresh_network_failure(self):
        self.request.side_effect = TimeoutError()

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.assertTrue(self.value["refresh_pending"])
        self.assertTrue(self.value["reauth_required"])

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.request.assert_called_once()

    def test_refresh_invalid_grant(self):
        self.request.side_effect = urllib.error.HTTPError(
            "https://example.invalid/token",
            400, "Bad Request", {},
            io.BytesIO(b'{"error":"invalid_grant"}')
        )
        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)
        self.assertTrue(self.value["reauth_required"])
        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)
        self.request.assert_called_once()

    def test_refresh_missing_token(self):
        self.value.pop("refresh_token")
        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)
        self.request.assert_not_called()

    def test_refresh_keyring_write_failure(self):
        with patch.dict(G, {
            "save": Mock(side_effect=RuntimeError("Keyring unavailable"))
        }):
            with self.assertRaises(RuntimeError):
                AUTH["refresh"](self.value)

        self.request.assert_not_called()

    def test_refresh_keyring_readback_failure(self):
        with patch.dict(G, {"save": Mock()}):
            with self.assertRaises(RuntimeError):
                AUTH["refresh"](self.value)

        self.request.assert_not_called()

    def test_rotation_persistence_failure(self):
        original_save = self.save_value

        def fail_new_credentials(value):
            if value.get("access_token") == "new-access":
                raise RuntimeError("Keyring write failed")
            original_save(value)

        self.request.return_value = {
            "access_token": "new-access",
            "refresh_token": "new-refresh",
            "expires_in": 3600
        }

        with patch.dict(G, {"save": fail_new_credentials}):
            with self.assertRaises(AUTH["ReauthRequired"]):
                AUTH["refresh"](self.value)

        self.assertTrue(self.value["refresh_pending"])

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.request.assert_called_once()

    def test_refresh_process_interruption(self):
        self.request.side_effect = KeyboardInterrupt()

        with self.assertRaises(KeyboardInterrupt):
            AUTH["refresh"](self.value)

        self.assertTrue(self.value["refresh_pending"])
        self.assertTrue(self.value["reauth_required"])

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.request.assert_called_once()

    def test_refresh_pending_blocks_status(self):
        self.value["refresh_pending"] = True
        self.value["reauth_required"] = True

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["status"]()

        self.request.assert_not_called()

    def test_refresh_pending_logout(self):
        self.value["refresh_pending"] = True
        self.value["reauth_required"] = True

        with self.assertRaises(AUTH["LogoutPending"]):
            AUTH["logout"]()

        self.assertEqual(self.value["logout_state"], "pending")
        self.request.assert_not_called()

    def test_rotation_rejects_same_refresh_token(self):
        self.request.return_value = {
            "access_token": "new-access",
            "refresh_token": self.value["refresh_token"],
            "expires_in": 3600
        }

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.assertTrue(self.value["refresh_pending"])

    def test_account_verification_success(self):
        self.value["verification_pending"] = True
        self.request.return_value = {"sub": "qa-user"}

        verified, profile = AUTH["verify_account"](self.value)

        self.assertEqual(verified["sub"], "qa-user")
        self.assertNotIn("verification_pending", verified)
        self.assertEqual(verified, self.value)

    def test_account_verification_mismatch(self):
        self.value["verification_pending"] = True
        self.request.return_value = {"sub": "other-user"}

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["verify_account"](self.value)

        self.assertTrue(self.value["reauth_required"])
        self.assertTrue(self.value["verification_pending"])
        self.assertEqual(self.value["sub"], "qa-user")

    def test_account_verification_network_failure(self):
        self.value["verification_pending"] = True
        original = dict(self.value)
        self.request.side_effect = TimeoutError()

        with self.assertRaises(TimeoutError):
            AUTH["verify_account"](self.value)

        self.assertEqual(self.value, original)

    def test_account_verification_recovery(self):
        self.value["verification_pending"] = True
        self.request.side_effect = [
            TimeoutError(),
            {"sub": "qa-user"}
        ]

        with self.assertRaises(TimeoutError):
            AUTH["verify_account"](self.value)

        verified, _ = AUTH["verify_account"](self.value)

        self.assertNotIn("verification_pending", verified)
        self.assertEqual(verified["sub"], "qa-user")
        self.assertEqual(self.request.call_count, 2)

    def test_account_verification_invalid_profile(self):
        self.value["verification_pending"] = True

        for profile in ({}, None, {"sub": ""}, {"sub": 123}):
            with self.subTest(profile=profile):
                self.request.return_value = profile

                with self.assertRaises(RuntimeError):
                    AUTH["verify_account"](self.value)

                self.assertTrue(self.value["verification_pending"])

    def test_account_verification_persistence_failure(self):
        self.value["verification_pending"] = True
        self.request.return_value = {"sub": "qa-user"}

        with patch.dict(G, {"save": Mock()}):
            with self.assertRaises(RuntimeError):
                AUTH["verify_account"](self.value)

        self.assertTrue(self.value["verification_pending"])

    def test_offline_preserves_session(self):
        import socket
        import errno

        original = dict(self.value)

        failures = (
            socket.gaierror(socket.EAI_AGAIN, "DNS unavailable"),
            OSError(errno.ECONNREFUSED, "Connection refused"),
            OSError(errno.ENETUNREACH, "Network unreachable"),
            OSError(errno.EHOSTUNREACH, "Host unreachable")
        )

        for failure in failures:
            with self.subTest(failure=failure):
                self.request.reset_mock()
                self.request.side_effect = urllib.error.URLError(failure)

                with self.assertRaises(AUTH["OfflineRefresh"]):
                    AUTH["refresh"](self.value)

                self.assertEqual(self.value, original)
                self.request.assert_called_once()

    def test_offline_reconnect_rotation(self):
        import errno

        self.request.side_effect = [
            urllib.error.URLError(
                OSError(errno.ENETUNREACH, "Offline")
            ),
            {
                "access_token": "new-access",
                "refresh_token": "new-refresh",
                "expires_in": 3600
            }
        ]

        with self.assertRaises(AUTH["OfflineRefresh"]):
            AUTH["refresh"](self.value)

        result = AUTH["refresh"](self.value)

        self.assertEqual(result["refresh_token"], "new-refresh")
        self.assertNotIn("refresh_pending", result)
        self.assertTrue(result["verification_pending"])
        self.assertEqual(self.request.call_count, 2)

    def test_ambiguous_network_failure_blocks_reuse(self):
        import errno

        original = dict(self.value)

        failures = (
            TimeoutError("Timeout"),
            ConnectionResetError(errno.ECONNRESET, "Reset"),
            BrokenPipeError(errno.EPIPE, "Broken pipe")
        )

        for failure in failures:
            with self.subTest(failure=failure):
                self.value = dict(original)
                self.request.reset_mock()
                self.request.side_effect = urllib.error.URLError(failure)

                with self.assertRaises(AUTH["ReauthRequired"]):
                    AUTH["refresh"](self.value)

                self.assertTrue(self.value["refresh_pending"])

                with self.assertRaises(AUTH["ReauthRequired"]):
                    AUTH["refresh"](self.value)

                self.request.assert_called_once()

    def test_offline_restore_persistence_failure(self):
        import errno

        original_save = self.save_value

        def fail_restore(value):
            if not value.get("refresh_pending"):
                raise RuntimeError("Restore failed")
            original_save(value)

        self.request.side_effect = urllib.error.URLError(
            OSError(errno.ENETUNREACH, "Offline")
        )

        with patch.dict(G, {"save": fail_restore}):
            with self.assertRaises(AUTH["ReauthRequired"]):
                AUTH["refresh"](self.value)

        self.assertTrue(self.value["refresh_pending"])
        self.assertTrue(self.value["reauth_required"])
        self.request.assert_called_once()

    def test_service_status_redacts_profile(self):
        output = io.StringIO()

        def fake_status():
            print(json.dumps({
                "state": "verified",
                "profile": {
                    "email": "private@example.com",
                    "sub": "private-subject"
                },
                "access_token": "private-token"
            }))

        with patch.dict(G, {"status": fake_status}):
            with redirect_stdout(output):
                AUTH["service_status"]()

        self.assertEqual(
            json.loads(output.getvalue()),
            {"state": "verified"}
        )

    def test_service_status_safe_errors(self):
        cases = (
            (AUTH["ReauthRequired"](), "reauth_required", 2),
            (AUTH["LogoutPending"](), "logout_pending", 4),
            (AUTH["OfflineRefresh"](), "offline", 0),
            (RuntimeError("private-token"), "error", 1)
        )

        for error, state, code in cases:
            with self.subTest(state=state):
                output = io.StringIO()
                with patch.dict(G, {
                    "status": Mock(side_effect=error)
                }):
                    with redirect_stdout(output):
                        with self.assertRaises(SystemExit) as raised:
                            AUTH["service_status"]()

                self.assertEqual(raised.exception.code, code)
                self.assertEqual(
                    json.loads(output.getvalue()),
                    {"state": state}
                )

    def test_service_status_redacts_http_error(self):
        output = io.StringIO()
        error = urllib.error.HTTPError(
            "https://example.com/private-token",
            503, "private-description", {},
            io.BytesIO(b'{"error":"private-token"}')
        )
        self.addCleanup(error.close)

        with patch.dict(G, {
            "status": Mock(side_effect=error)
        }):
            with redirect_stdout(output):
                with self.assertRaises(SystemExit) as raised:
                    AUTH["service_status"]()

        self.assertEqual(raised.exception.code, 1)
        self.assertEqual(
            json.loads(output.getvalue()),
            {"state": "error", "http_status": 503}
        )

    def test_verification_barrier_write_failure(self):
        with patch.dict(G, {
            "save": Mock(side_effect=RuntimeError("Keyring unavailable"))
        }):
            with self.assertRaises(RuntimeError):
                AUTH["verify_account"](self.value)

        self.request.assert_not_called()

    def test_mismatch_persistence_preserves_barrier(self):
        original_save = self.save_value

        def fail_blocked_state(value):
            if value.get("reauth_required"):
                raise RuntimeError("Keyring write failed")
            original_save(value)

        self.request.return_value = {"sub": "foreign-account"}

        with patch.dict(G, {"save": fail_blocked_state}):
            with self.assertRaises(RuntimeError):
                AUTH["verify_account"](self.value)

        self.assertTrue(self.value["verification_pending"])
        self.assertEqual(self.value["sub"], "qa-user")

    def test_network_failure_preserves_barrier(self):
        self.request.side_effect = TimeoutError("Offline")

        with self.assertRaises(TimeoutError):
            AUTH["verify_account"](self.value)

        self.assertTrue(self.value["verification_pending"])
        self.assertEqual(self.value["sub"], "qa-user")

    def test_pending_refresh_requires_verification(self):
        self.value["verification_pending"] = True
        self.request.side_effect = TimeoutError()

        with self.assertRaises(TimeoutError):
            AUTH["refresh"](self.value)

        self.request.assert_called_once_with(
            "userinfo", token=self.value["access_token"]
        )
        self.assertTrue(self.value["verification_pending"])

    def test_pending_refresh_401_blocks_rotation(self):
        self.value["verification_pending"] = True

        error = urllib.error.HTTPError(
            "https://example.invalid/userinfo",
            401, "Unauthorized", {}, io.BytesIO(b"")
        )
        self.addCleanup(error.close)
        self.request.side_effect = error

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](self.value)

        self.request.assert_called_once()
        self.assertTrue(self.value["reauth_required"])
        self.assertTrue(self.value["verification_pending"])

    def test_keyring_failure_preserves_security_barrier(self):
        original = dict(self.value)

        with patch.dict(G, {
            "save": Mock(
                side_effect=RuntimeError("Keyring unavailable")
            )
        }):
            with self.assertRaises(RuntimeError):
                AUTH["require_reauth"](self.value)

        self.assertEqual(self.value, original)
        self.assertTrue(AUTH["security_barrier_active"]())

        fresh = runpy.run_path(str(ROOT / "bridge/locus-auth"))

        with self.assertRaises(fresh["ReauthRequired"]):
            fresh["ensure_active"](original)

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](original)

        self.request.assert_not_called()

    def test_barrier_write_failure_prevents_state_update(self):
        save = Mock()

        with patch.dict(G, {
            "set_security_barrier": Mock(
                side_effect=OSError("Storage unavailable")
            ),
            "save": save
        }):
            with self.assertRaises(OSError):
                AUTH["require_reauth"](self.value)

        save.assert_not_called()
        self.request.assert_not_called()

    def test_identity_mismatch_sets_barrier(self):
        self.request.return_value = {"sub": "other-user"}

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["verify_account"](self.value)

        self.assertTrue(AUTH["security_barrier_active"]())
        self.assertTrue(self.value["reauth_required"])

    def test_verified_logout_clears_barrier(self):
        AUTH["set_security_barrier"]()
        AUTH["finish_logout"]()

        self.assertIsNone(self.value)
        self.assertFalse(AUTH["security_barrier_active"]())

    def test_failed_logout_preserves_barrier(self):
        AUTH["set_security_barrier"]()

        with patch.dict(G, {"clear": Mock()}):
            with self.assertRaises(RuntimeError):
                AUTH["finish_logout"]()

        self.assertTrue(AUTH["security_barrier_active"]())

    def test_empty_keyring_logout_clears_barrier(self):
        self.value = None
        AUTH["set_security_barrier"]()
        AUTH["logout"]()

        self.assertFalse(AUTH["security_barrier_active"]())
        self.request.assert_not_called()

    def test_login_recovery_clears_verified_barrier(self):
        AUTH["set_security_barrier"]()
        self.request.return_value = {"sub": "new-user"}

        AUTH["complete_login"]("client", {
            "access_token": "new-access",
            "refresh_token": "new-refresh",
            "expires_in": 3600
        })

        self.assertEqual(self.value["sub"], "new-user")
        self.assertFalse(AUTH["security_barrier_active"]())
        self.assertFalse(self.value.get("verification_pending"))

    def test_login_recovery_invalid_identity_keeps_barrier(self):
        AUTH["set_security_barrier"]()
        self.request.return_value = {}

        with self.assertRaises(RuntimeError):
            AUTH["complete_login"]("client", {
                "access_token": "new-access",
                "refresh_token": "new-refresh",
                "expires_in": 3600
            })

        self.assertTrue(AUTH["security_barrier_active"]())

    def test_login_recovery_storage_failure_keeps_barrier(self):
        AUTH["set_security_barrier"]()

        with patch.dict(G, {
            "save": Mock(side_effect=RuntimeError("Storage failed"))
        }):
            with self.assertRaises(RuntimeError):
                AUTH["complete_login"]("client", {
                    "access_token": "new-access",
                    "refresh_token": "new-refresh",
                    "expires_in": 3600
                })

        self.assertTrue(AUTH["security_barrier_active"]())
        self.request.assert_not_called()

    def test_reauth_survives_reload(self):
        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["require_reauth"](self.value)

        persisted = G["load"]()
        self.assertTrue(persisted["reauth_required"])
        self.assertTrue(persisted["verification_pending"])

        with self.assertRaises(AUTH["ReauthRequired"]):
            AUTH["refresh"](persisted)

        self.request.assert_not_called()

    def test_reauth_persistence_failure_is_not_success(self):
        with patch.dict(G, {
            "save": Mock(side_effect=RuntimeError("Keyring unavailable"))
        }):
            with self.assertRaises(RuntimeError):
                AUTH["require_reauth"](self.value)

        self.request.assert_not_called()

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
            500, "QA", {}, io.BytesIO(b"")
        )
        self.addCleanup(self.request.side_effect.close)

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

    def test_choose_auth_browser_respects_env_override(self):
        with patch.dict(G, {
            "os": Mock(environ={"LOCUS_AUTH_BROWSER": "firefox"}),
            "shutil": Mock(which=lambda b: "/usr/bin/firefox" if b == "firefox" else None),
        }):
            self.assertEqual(AUTH["choose_auth_browser"](), ["/usr/bin/firefox"])

    def test_choose_auth_browser_uses_the_default_browser(self):
        with patch.dict(G, {
            "os": Mock(environ={}),
            "shutil": Mock(which=lambda b: "/usr/bin/" + b),
        }):
            self.assertEqual(AUTH["choose_auth_browser"](), ["xdg-open"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
