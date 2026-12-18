import contextlib
import io
import json
import runpy
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class CLIContractTests(unittest.TestCase):

    def check_contract(self, script, exception, state, code):
        path = ROOT / "bridge" / script
        source = path.read_text()

        marker = 'if __name__ == "__main__":'
        self.assertEqual(source.count(marker), 1)

        namespace = runpy.run_path(str(path))

        if script == "locus-mcp" and exception != "AccountMismatch":
            error = namespace["AUTH"][exception]
        else:
            error = namespace[exception]

        def fail():
            raise error("synthetic QA error")

        namespace["main"] = fail
        namespace["__name__"] = "__main__"

        output = io.StringIO()

        with contextlib.redirect_stdout(output):
            with self.assertRaises(SystemExit) as caught:
                exec(
                    compile(
                        source[source.index(marker):],
                        str(path),
                        "exec"
                    ),
                    namespace
                )

        self.assertEqual(caught.exception.code, code)
        self.assertEqual(json.loads(output.getvalue()), {
            "state": state
        })

    def test_auth_offline(self):
        self.check_contract(
            "locus-auth", "OfflineRefresh", "offline", 6
        )

    def test_auth_reauth(self):
        self.check_contract(
            "locus-auth", "ReauthRequired", "reauth_required", 2
        )

    def test_auth_logout_pending(self):
        self.check_contract(
            "locus-auth", "LogoutPending", "logout_pending", 4
        )

    def test_mcp_offline(self):
        self.check_contract(
            "locus-mcp", "OfflineRefresh", "offline", 6
        )

    def test_mcp_busy(self):
        self.check_contract(
            "locus-mcp", "AuthBusy", "busy", 5
        )

    def test_mcp_reauth(self):
        self.check_contract(
            "locus-mcp", "ReauthRequired", "reauth_required", 2
        )

    def test_mcp_logout_pending(self):
        self.check_contract(
            "locus-mcp", "LogoutPending", "logout_pending", 4
        )

    def test_mcp_account_mismatch(self):
        self.check_contract(
            "locus-mcp", "AccountMismatch", "account_mismatch", 3
        )

    def test_auth_busy_contract(self):
        self.check_busy("status", 5)

    def test_service_busy_contract(self):
        self.check_busy("service-status", 0)

    def check_busy(self, command, expected_code):
        from unittest.mock import patch

        auth = runpy.run_path(str(ROOT / "bridge/locus-auth"))
        g = auth["main"].__globals__

        def busy(*args, **kwargs):
            raise auth["AuthBusy"]("synthetic lock")

        output = io.StringIO()

        with patch.dict(g, {"acquire_auth_lock": busy}):
            with patch("sys.argv", ["locus-auth", command]):
                with contextlib.redirect_stdout(output):
                    if expected_code:
                        with self.assertRaises(SystemExit) as caught:
                            auth["main"]()
                        self.assertEqual(
                            caught.exception.code, expected_code
                        )
                    else:
                        auth["main"]()

        self.assertEqual(json.loads(output.getvalue()), {
            "state": "busy"
        })


if __name__ == "__main__":
    unittest.main()
