import io
import json
import runpy
import unittest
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


if __name__ == "__main__":
    unittest.main(verbosity=2)
