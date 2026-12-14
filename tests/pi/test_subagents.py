"""Nix-backed upstream integration tests; see tests/pi/subagents.nix."""

from contextlib import ExitStack
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
from queue import Queue
import subprocess
import tempfile
import threading
import time
import unittest

from test_command_palette import PI, Terminal


BRIDGE = os.environ.get("PI_TEST_SUBAGENTS_BRIDGE")
ACTIVATION = os.environ.get("PI_TEST_SUBAGENTS_ACTIVATION")
AGENT_DIR = os.environ.get("PI_TEST_SUBAGENTS_AGENT_DIR")


def apply_settings(agent):
    script = Path(ACTIVATION).read_text().replace(AGENT_DIR, str(agent))
    return subprocess.run(["bash", "-c", script], capture_output=True, text=True)


@unittest.skipUnless(ACTIVATION and AGENT_DIR, "Build tests/pi/subagents.nix to test the settings merger")
class SubagentSettingsTest(unittest.TestCase):
    def test_settings_merge_preserves_unmanaged_values_and_refuses_invalid_file(self):
        with tempfile.TemporaryDirectory() as root:
            agent = Path(root) / "agent"
            target = agent / "extensions" / "subagent" / "config.json"
            result = apply_settings(agent)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(target.stat().st_mode & 0o777, 0o600)
            target.write_text('{"scheduledRuns":{"enabled":true,"local":1},"timeoutMs":5000}')
            result = apply_settings(agent)
            self.assertEqual(result.returncode, 0, result.stderr)
            config = json.loads(target.read_text())
            self.assertEqual(config["scheduledRuns"], {"enabled": False, "local": 1})
            self.assertEqual(config["timeoutMs"], 5000)
            for invalid in ("not JSON", "[]"):
                target.write_text(invalid)
                self.assertNotEqual(apply_settings(agent).returncode, 0)
                self.assertEqual(target.read_text(), invalid)


@unittest.skipUnless(PI and BRIDGE and ACTIVATION and AGENT_DIR, "Build tests/pi/subagents.nix to test upstream")
class UpstreamSubagentsTest(unittest.TestCase):
    def test_foreground_background_and_cancellation(self):
        requests = Queue()
        release = threading.Event()

        class ModelHandler(BaseHTTPRequestHandler):
            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                messages = json.dumps(body["messages"])
                requests.put(messages)
                if "Hold this request" in messages:
                    release.wait(timeout=15)
                try:
                    self.send_response(200)
                    self.send_header("Content-Type", "text/event-stream")
                    self.end_headers()
                    reply = "Fixture background result" if "Return a background result" in messages else "Fixture child result"
                    for delta, reason in (({"role": "assistant", "content": reply}, None), ({}, "stop")):
                        data = json.dumps({"id": "fixture", "choices": [{"index": 0, "delta": delta, "finish_reason": reason}]})
                        self.wfile.write(f"data: {data}\n\n".encode())
                    self.wfile.write(b"data: [DONE]\n\n")
                except (BrokenPipeError, ConnectionResetError):
                    pass  # An aborted child disconnects the test model.

            def log_message(self, *_):
                pass

        with (
            tempfile.TemporaryDirectory() as root,
            ThreadingHTTPServer(("127.0.0.1", 0), ModelHandler) as server,
            ExitStack() as lifecycle,
        ):
            threading.Thread(target=server.serve_forever, daemon=True).start()
            lifecycle.callback(server.shutdown)
            lifecycle.callback(release.set)
            home = Path(root)
            agent = home / "agent"
            (agent / "extensions").mkdir(parents=True)
            (agent / "extensions" / "pi-subagents.ts").symlink_to(BRIDGE)
            result = apply_settings(agent)
            self.assertEqual(result.returncode, 0, result.stderr)
            (agent / "models.json").write_text(json.dumps({"providers": {"fixture": {
                "baseUrl": f"http://127.0.0.1:{server.server_port}/v1",
                "api": "openai-completions", "apiKey": "fixture", "models": [{"id": "fixture-model"}],
            }}}))

            def await_output(expected):
                deadline = time.monotonic() + 15
                while time.monotonic() < deadline:
                    if any(expected in output.read_text() for output in home.glob("pi-subagents-uid-*/artifacts/*_output.md")):
                        return
                    time.sleep(0.1)
                self.fail(f"No retained child output contained {expected!r}")

            with Terminal(home, agent, "regular") as terminal:
                terminal.expect("[Extensions]")
                terminal.send(b"/run reviewer Return the fixture result\r")
                self.assertIn("Return the fixture result", requests.get(timeout=15))
                await_output("Fixture child result")
                terminal.send(b"/run reviewer Hold this request\r")
                self.assertIn("Hold this request", requests.get(timeout=15))
                terminal.send(b"\x1b")
                terminal.expect("Cancelled")
                terminal.send(b"/run reviewer Return a background result --bg\r")
                self.assertIn("Return a background result", requests.get(timeout=15))
                await_output("Fixture background result")
