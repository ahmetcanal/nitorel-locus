import io
import json
import runpy
import unittest
import tempfile
import urllib.error
from pathlib import Path
from unittest.mock import patch, Mock

ROOT = Path(__file__).resolve().parents[1]
MCP = runpy.run_path(str(ROOT / "bridge/locus-mcp"))
APP = MCP["personal_app"]

BASE = {
    "subject": "qa-user",
    "date": "2026-12-17"
}

HABIT = {
    "id": "h1",
    "name": "QA Habit",
    "progress": 1,
    "target": 1,
    "complete": True
}

OP = "locus-habit-test-0001"
UID = "12345678-1234-4234-8234-123456789012"


class MCPTests(unittest.TestCase):

    def invoke(self, command, payload, response):
        execute = Mock(return_value=response)

        with patch("sys.stdin", io.StringIO(json.dumps(payload))):
            with patch.dict(APP.__globals__, {"execute": execute}):
                result = APP(command)

        return result, execute

    def recent(self, source, response):
        execute = Mock(return_value=response)
        function = MCP["recent"]
        payload = json.dumps({"subject": "qa-user", "source": source})

        with patch("sys.stdin", io.StringIO(payload)):
            with patch.dict(function.__globals__, {"execute": execute}):
                return function(), execute

    def agent_context(self, payload, responses):
        function = MCP["agent_context_check"]
        execute = Mock(side_effect=responses)
        with patch("sys.stdin", io.StringIO(json.dumps(payload))):
            with patch.dict(function.__globals__, {"execute": execute}):
                return function(), execute

    def test_agent_context_account_bound_metadata_only(self):
        rule = "12345678-1234-4234-8234-123456789013"
        secret_body = "PRIVATE RULE BODY"
        payload = {"subject": "qa-user", "project_id": UID, "rule_ids": [rule],
                   "checkpoint_project": "qa"}
        r, execute = self.agent_context(payload, [
            {"project": {"id": UID}, "version": 5},
            {"id": rule, "imza": "v1", "metin": secret_body},
            {"records": [{"id": UID, "kind": "checkpoint", "project": "qa", "status": "active", "revision": 3, "body": secret_body}]}
        ])
        self.assertEqual(r["state"], "ready")
        self.assertFalse(r["model_invoked"])
        self.assertNotIn(secret_body, json.dumps(r))
        self.assertEqual(r["checkpoint"]["revision"], 3)
        self.assertEqual([c.args[1]["name"] for c in execute.call_args_list],
                         ["get_marks_project", "read_marks_writing", "resume_session"])
        self.assertTrue(all(c.kwargs["expected_subject"] == "qa-user" for c in execute.call_args_list))

    def test_agent_context_no_context_forgery(self):
        with self.assertRaises(ValueError):
            self.agent_context({"subject": "qa-user", "project_id": UID,
                                "rule_ids": [UID], "project_verified": True}, [])
        with self.assertRaises(MCP["AccountMismatch"]):
            self.agent_context({"project_id": UID, "rule_ids": [UID]}, [])

    def test_agent_context_mismatched_rule(self):
        with self.assertRaises(RuntimeError):
            self.agent_context({"subject": "qa-user", "project_id": UID, "rule_ids": [UID]},
                               [{"project": {"id": UID}, "version": 5},
                                {"id": "other", "imza": "v1", "metin": "test"}])

    def test_agent_context_checkpoint_permission_fails_closed(self):
        with self.assertRaises(MCP["MCPToolError"]):
            self.agent_context({"subject": "qa-user", "project_id": UID, "rule_ids": [UID],
                                "checkpoint_project": "qa"},
                               [{"project": {"id": UID}, "version": 5},
                                {"id": UID, "imza": "v1", "metin": "test"},
                                MCP["MCPToolError"]({"code": "permission_denied", "scope": "memory:read"})])

    def test_agent_context_empty_or_stale_checkpoint(self):
        for records in ([], [{"id": UID, "kind": "checkpoint", "project": "qa", "status": "superseded", "revision": 3}]):
            with self.assertRaises(RuntimeError):
                self.agent_context({"subject": "qa-user", "project_id": UID, "rule_ids": [UID], "checkpoint_project": "qa"},
                                   [{"project": {"id": UID}, "version": 5},
                                    {"id": UID, "imza": "v1", "metin": "test"},
                                    {"records": records}])

    def test_recent_dump_skips_done_notes(self):
        result, execute = self.recent("dump", {"items": [
            {"id": "a", "text": " Open ", "done": False},
            {"id": "b", "text": "Finished", "done": True}
        ]})
        self.assertEqual([i["text"] for i in result["items"]], ["Open"])
        execute.assert_called_once_with("tools/call", {
            "name": "list_dump_notes",
            "arguments": {"list": "*", "view": "active"}
        }, expected_subject="qa-user")

    def test_recent_marks_keeps_only_web_links(self):
        result, _ = self.recent("marks", {"items": [
            {"id": "a", "title": "Docs", "url": "https://example.com/a"},
            {"id": "b", "title": "Local", "url": "file:///etc/passwd"},
            {"id": "c", "url": "https://example.com/c", "note": "Why"}
        ]})
        self.assertEqual(
            [(i["title"], i["link"]) for i in result["items"]],
            [("Docs", "https://example.com/a"), ("Local", ""),
             ("https://example.com/c", "https://example.com/c")]
        )

    def test_recent_rejects_unknown_source_and_missing_account(self):
        with self.assertRaises(ValueError):
            self.recent("habit", {})
        with patch("sys.stdin", io.StringIO('{"source": "dump"}')):
            with self.assertRaises(MCP["AccountMismatch"]):
                MCP["recent"]()

    def test_habit_list(self):
        result, execute = self.invoke("habit-list", BASE, {
            "date": BASE["date"],
            "habits": [HABIT]
        })
        self.assertEqual(result["state"], "ready")
        execute.assert_called_once_with("tools/call", {
            "name": "list_habits",
            "arguments": {"date": BASE["date"]}
        }, expected_subject="qa-user")

    def test_habit_check_in(self):
        payload = {
            **BASE,
            "habit_id": "h1",
            "action": "complete",
            "expected_progress": 0,
            "operation_id": OP
        }
        result, execute = self.invoke("habit-check-in", payload, {
            "date": BASE["date"],
            "operation_id": OP,
            "habits": [HABIT]
        })
        self.assertEqual(result["state"], "saved")
        execute.assert_called_once_with("tools/call", {
            "name": "check_in_habit",
            "arguments": {
                k: v for k, v in payload.items()
                if k != "subject"
            }
        }, expected_subject="qa-user")

    def test_day_list(self):
        result, execute = self.invoke("day-list", BASE, {
            "entries": []
        })
        self.assertEqual(result["state"], "ready")
        execute.assert_called_once_with("tools/call", {
            "name": "list_day_entries",
            "arguments": {"date": BASE["date"], "offset": 0}
        }, expected_subject="qa-user")

    def test_day_create(self):
        payload = {
            **BASE,
            "id": UID,
            "text": "QA entry",
            "mood": "denge"
        }
        result, execute = self.invoke("day-create", payload, {
            "id": UID
        })
        self.assertEqual(result["state"], "saved")
        execute.assert_called_once_with("tools/call", {
            "name": "create_day_entry",
            "arguments": {
                k: v for k, v in payload.items()
                if k != "subject"
            }
        }, expected_subject="qa-user")

    def test_invalid_dates(self):
        for value in ("2026-02-30", "20261217", "", None):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    self.invoke("habit-list", {
                        **BASE, "date": value
                    }, {})

    def test_missing_subject(self):
        with self.assertRaises(MCP["AccountMismatch"]):
            self.invoke("habit-list", {
                **BASE, "subject": ""
            }, {})

    def test_unverified_day_write(self):
        with self.assertRaises(RuntimeError):
            self.invoke("day-create", {
                **BASE,
                "id": UID,
                "text": "QA"
            }, {"id": "wrong-id"})

    def test_unverified_habit_write(self):
        with self.assertRaises(RuntimeError):
            self.invoke("habit-check-in", {
                **BASE,
                "habit_id": "h1",
                "action": "complete",
                "expected_progress": 0,
                "operation_id": OP
            }, {
                "date": BASE["date"],
                "operation_id": "wrong-operation",
                "habits": [HABIT]
            })


class MCPExecutionSecurityTests(unittest.TestCase):

    def setUp(self):
        self.execute = MCP["execute"]
        self.globals = self.execute.__globals__

        self.session = {
            "sub": "qa-user",
            "access_token": "old-access",
            "refresh_token": "old-refresh",
            "expires_at": 0
        }

        self.rotated = {
            **self.session,
            "access_token": "new-access",
            "refresh_token": "new-refresh",
            "expires_at": 9999999999,
            "verification_pending": True
        }

        self.verified = dict(self.rotated)
        self.verified.pop("verification_pending")

        self.auth = {
            "ReauthRequired": self.globals["AUTH"]["ReauthRequired"]
        }
        self.auth["AuthBusy"] = self.globals["AUTH"]["AuthBusy"]
        self.auth["acquire_auth_lock"] = Mock()
        self.auth["load"] = Mock(return_value=self.session)
        self.auth["ensure_active"] = Mock()
        self.auth["refresh"] = Mock(return_value=self.rotated)
        self.auth["verify_account"] = Mock(
            return_value=(self.verified, {"sub": "qa-user"})
        )

        self.auth["verify_pending_account"] = (
            self.auth["verify_account"]
        )

        self.auth["require_reauth"] = Mock(
            side_effect=self.auth["ReauthRequired"]()
        )

        self.rpc = Mock(return_value={"ok": True})

        runtime = tempfile.TemporaryDirectory()
        self.addCleanup(runtime.cleanup)

        env = patch.dict(
            "os.environ", {"XDG_RUNTIME_DIR": runtime.name}
        )
        env.start()
        self.addCleanup(env.stop)

        context = patch.dict(self.globals, {
            "AUTH": self.auth,
            "rpc": self.rpc
        })
        context.start()
        self.addCleanup(context.stop)

    def call(self):
        return self.execute(
            "tools/call", {},
            expected_subject="qa-user"
        )

    def test_refresh_verified_before_rpc(self):
        def rpc(token, method, params):
            self.auth["verify_account"].assert_called_once()
            self.assertEqual(token, "new-access")
            return {"ok": True}

        self.rpc.side_effect = rpc
        self.assertEqual(self.call(), {"ok": True})

    def test_verification_failure_blocks_rpc(self):
        self.auth["verify_account"].side_effect = (
            self.auth["ReauthRequired"]()
        )

        with self.assertRaises(self.auth["ReauthRequired"]):
            self.call()

        self.rpc.assert_not_called()

    def test_verification_network_failure_blocks_rpc(self):
        self.auth["verify_account"].side_effect = TimeoutError()

        with self.assertRaises(TimeoutError):
            self.call()

        self.rpc.assert_not_called()

    def test_verified_subject_mismatch_blocks_rpc(self):
        self.auth["verify_account"].return_value = (
            {**self.verified, "sub": "other-user"},
            {"sub": "other-user"}
        )

        with self.assertRaises(MCP["AccountMismatch"]):
            self.call()

        self.rpc.assert_not_called()

    def test_pending_verification_after_restart(self):
        self.auth["load"].return_value = self.rotated

        self.call()

        self.auth["refresh"].assert_not_called()
        self.auth["verify_account"].assert_called_once()
        self.rpc.assert_called_once()

    def test_no_second_refresh_after_rpc_401(self):
        error = urllib.error.HTTPError(
            "https://example.invalid/mcp",
            401, "Unauthorized", {}, io.BytesIO(b"")
        )
        self.addCleanup(error.close)
        self.rpc.side_effect = error

        with self.assertRaises(self.auth["ReauthRequired"]):
            self.call()

        self.auth["refresh"].assert_called_once()
        self.auth["require_reauth"].assert_called_once_with(
            self.verified
        )
        self.rpc.assert_called_once()


if __name__ == "__main__":
    unittest.main(verbosity=2)
