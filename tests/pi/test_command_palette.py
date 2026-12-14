"""Offline PTY smoke test: python3 -m unittest discover -s tests/pi."""

from contextlib import ExitStack
import errno
import fcntl
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import pty
from queue import Queue
import select
import shutil
import struct
import subprocess
import tempfile
import termios
import threading
import time
import unittest


PI = shutil.which("pi")
CONFIG = Path(__file__).resolve().parents[2] / "config" / "pi"


class Terminal:
    def __init__(self, home, agent, mode):
        self.fd, slave = pty.openpty()
        try:
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 96, 0, 0))
            self.process = subprocess.Popen(
                [
                    PI, "--agent-dir", str(agent), "--offline", "--no-session", "--no-approve",
                    "--no-context-files", "--tui-mode", mode,
                ],
                cwd=home, stdin=slave, stdout=slave, stderr=slave,
                env={
                    "HOME": str(home), "TMPDIR": str(home), "PATH": os.environ["PATH"],
                    "TERM": "xterm-256color",
                },
            )
        finally:
            os.close(slave)
        self.pending = b""

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=3)
        os.close(self.fd)

    def send(self, keys):
        os.write(self.fd, keys)

    def expect(self, text):
        deadline = time.monotonic() + 12
        needle = text.encode()
        while needle not in self.pending:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([self.fd], [], [], remaining)[0]:
                raise AssertionError(f"Missing {text!r} in terminal output: {self.pending[-3000:]!r}")
            try:
                self.pending += os.read(self.fd, 65536)
            except OSError as error:
                if error.errno != errno.EIO:
                    raise
                raise AssertionError(f"Pi exited while waiting for {text!r}: {self.pending[-3000:]!r}") from error
        _, self.pending = self.pending.split(needle, 1)


@unittest.skipUnless(PI, "Pi must be installed for the PTY smoke test")
class CommandPaletteTest(unittest.TestCase):
    def test_stash_survives_restart_and_restores_without_sending(self):
        for mode in ("regular", "fullscreen"):
            with self.subTest(mode=mode):
                self.check_stash_workflow(mode)

    def check_stash_workflow(self, mode):
        with tempfile.TemporaryDirectory() as root:
            home = Path(root)
            agent = home / "agent"
            (agent / "extensions").mkdir(parents=True)
            (agent / "prompts").mkdir()
            # Use symlinks like Home Manager does.
            (agent / "extensions" / "command-palette.ts").symlink_to(CONFIG / "command-palette.ts")
            (agent / "keybindings.json").symlink_to(CONFIG / "keybindings.json")
            (agent / "prompts" / "palette-test.md").write_text("Test reusable prompt.\n")
            store = agent / "prompt-stash"

            for query, result in (
                (b"rload", "/reload"),
                (b"manage mcp servers", "/mcp"),
                (b"palette-test", "/palette-test"),
            ):
                with Terminal(home, agent, mode) as terminal:
                    terminal.expect("Warning: No models available.")
                    terminal.send(b"\x10")
                    terminal.expect("Command palette")
                    terminal.send(query)
                    terminal.expect(f"→ {result}")

            with Terminal(home, agent, mode) as terminal:
                terminal.expect("Warning: No models available.")
                terminal.send(b"First line\x0aSecond line")
                terminal.expect("Second line")
                terminal.send(b"\x10")
                terminal.expect("Stash prompt")
                terminal.send(b"\r")
                terminal.expect("Draft stashed.")
                [saved] = list(store.glob("*.txt"))
                self.assertEqual(saved.read_text(), "First line\nSecond line")
                self.assertEqual(saved.stat().st_mode & 0o777, 0o600)

            with Terminal(home, agent, mode) as terminal:
                terminal.expect("Warning: No models available.")
                terminal.send(b"Unsaved work")
                terminal.expect("Unsaved work")
                terminal.send(b"\x10")
                terminal.expect("Command palette")
                terminal.send(b"stash pop\r")
                terminal.expect("Stash or clear the current draft first.")
                self.assertTrue(saved.exists())
                terminal.send(b"\x03\x10")  # clear the editor, then reopen the palette
                terminal.expect("Command palette")
                terminal.send(b"stash list\r")
                terminal.expect("Stashed prompts")
                terminal.expect("First line")
                terminal.send(b"\r")
                terminal.expect("Draft restored.")
                terminal.expect("Second line")
                self.assertEqual(list(store.glob("*.txt")), [])

                terminal.send(b"\x10")
                terminal.expect("Command palette")
                terminal.send(b"stash prompt\r")
                terminal.expect("Draft stashed.")
                terminal.send(b"\x10")
                terminal.expect("Command palette")
                terminal.send(b"stash list\r")
                terminal.expect("Stashed prompts")
                terminal.send(b"\x04")
                terminal.expect("Delete stashed prompt?")
                self.assertEqual(len(list(store.glob("*.txt"))), 1)
                terminal.send(b"\r")
                terminal.expect("Stashed draft deleted.")
                self.assertEqual(list(store.glob("*.txt")), [])

    def test_queue_attaches_two_skills_once_without_replacing_draft(self):
        requests = Queue()

        class ModelHandler(BaseHTTPRequestHandler):
            def do_POST(self):
                requests.put(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
                chunks = [
                    {"delta": {"role": "assistant", "content": "Fixture reply"}, "finish_reason": None},
                    {"delta": {}, "finish_reason": "stop"},
                ]
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.end_headers()
                for choice in chunks:
                    data = json.dumps({"id": "fixture", "choices": [{"index": 0, **choice}]})
                    self.wfile.write(f"data: {data}\n\n".encode())
                self.wfile.write(b"data: [DONE]\n\n")

            def log_message(self, *_):
                pass

        with (
            tempfile.TemporaryDirectory() as root,
            ThreadingHTTPServer(("127.0.0.1", 0), ModelHandler) as server,
            ExitStack() as lifecycle,
        ):
            threading.Thread(target=server.serve_forever, daemon=True).start()
            lifecycle.callback(server.shutdown)
            home = Path(root)
            agent = home / "agent"
            (agent / "extensions").mkdir(parents=True)
            (agent / "extensions" / "command-palette.ts").symlink_to(CONFIG / "command-palette.ts")
            (agent / "keybindings.json").symlink_to(CONFIG / "keybindings.json")
            for name in ("first-skill", "second-skill"):
                location = agent / "skills" / name
                location.mkdir(parents=True)
                (location / "SKILL.md").write_text(f"---\nname: {name}\ndescription: Test skill\n---\nInstruction for {name}.\n")
            (agent / "models.json").write_text(json.dumps({"providers": {"fixture": {
                "baseUrl": f"http://127.0.0.1:{server.server_port}/v1",
                "api": "openai-completions", "apiKey": "fixture", "models": [{"id": "fixture-model"}],
            }}}))

            with Terminal(home, agent, "fullscreen") as terminal:
                terminal.expect("[Extensions]")
                terminal.send(b"Original draft")
                terminal.expect("Original draft")
                terminal.send(b"\x10")
                terminal.expect("Command palette")
                terminal.send(b"queue skills\r")
                terminal.expect("Skills for next prompt")
                terminal.send(b"first\r")
                terminal.expect("Skills for next turn: first-skill")
                terminal.send(b"\x15second\r")
                terminal.expect("Skills for next turn: first-skill, second-skill")
                terminal.send(b"\x10\r")
                terminal.expect("Fixture reply")
                first = json.dumps(requests.get(timeout=2)["messages"])
                for value in ("Original draft", "Instruction for first-skill.", "Instruction for second-skill."):
                    self.assertEqual(first.count(value), 1)

                terminal.send(b"Next prompt\r")
                terminal.expect("Fixture reply")
                second = json.dumps(requests.get(timeout=2)["messages"])
                self.assertIn("Next prompt", second)
                for value in ("Instruction for first-skill.", "Instruction for second-skill."):
                    # The original skill context is still in conversation history, but isn't duplicated.
                    self.assertEqual(second.count(value), 1)
