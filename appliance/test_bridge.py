"""Unit and security tests for appliance/blood-tv-bridge.py."""

from __future__ import annotations

import importlib.util
import json
import sqlite3
import stat
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

BRIDGE_PATH = Path(__file__).resolve().parent / "blood-tv-bridge.py"
SPEC = importlib.util.spec_from_file_location("blood_tv_bridge", BRIDGE_PATH)
assert SPEC is not None and SPEC.loader is not None
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)


class BridgeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.web_dir = root / "web"
        self.web_dir.mkdir()
        (self.web_dir / "index.html").write_text("<html><body>Blood TV</body></html>", encoding="utf-8")
        (self.web_dir / "tv_core.wasm").write_bytes(b"\x00asm\x01\x00\x00\x00")

        self.db_path = root / "library.db"
        conn = sqlite3.connect(self.db_path)
        conn.execute(
            "CREATE TABLE media_library (path TEXT PRIMARY KEY, title TEXT NOT NULL, duration_sec INTEGER NOT NULL DEFAULT 0, resume_sec INTEGER NOT NULL DEFAULT 0)"
        )
        conn.execute(
            "INSERT INTO media_library (path, title, duration_sec, resume_sec) VALUES (?, ?, ?, ?)",
            ("/tmp/sample.mkv", "Sample Movie", 3600, 120),
        )
        conn.commit()
        conn.close()

        self.cfg = bridge.BridgeConfig(
            web_dir=self.web_dir,
            host_bin=None,
            db_path=self.db_path,
            media_dir=None,
            live=False,
            token="test-token-123",
        )
        self.server = bridge.create_server(self.cfg, port=0)
        self.port = int(self.server.server_address[1])
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.cfg.close()
        self.tmp.cleanup()

    def _post_action(self, payload: dict[str, object], extra_headers: dict[str, str] | None = None) -> tuple[int, dict[str, object]]:
        headers = {
            "Content-Type": "application/json",
            "X-Blood-TV-Token": "test-token-123",
        }
        if extra_headers:
            headers.update(extra_headers)
        req = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/action",
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req) as res:
                return res.status, json.loads(res.read().decode("utf-8"))
        except urllib.error.HTTPError as err:
            body = json.loads(err.read().decode("utf-8"))
            err.close()
            return err.code, body

    def test_static_health_library_and_private_runtime_dir(self) -> None:
        mode = stat.S_IMODE(self.cfg.runtime_dir.stat().st_mode)
        self.assertEqual(mode, 0o700)

        with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/") as res:
            self.assertEqual(res.status, 200)
            self.assertIn("Blood TV", res.read().decode("utf-8"))

        with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/api/health") as res:
            health = json.loads(res.read().decode("utf-8"))
            self.assertTrue(health["bridge"])
            self.assertFalse(health["live"])
            self.assertEqual(health["token"], "test-token-123")

        with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/api/library") as res:
            lib = json.loads(res.read().decode("utf-8"))
            self.assertTrue(lib["ok"])
            self.assertEqual(len(lib["items"]), 1)
            self.assertEqual(lib["items"][0]["title"], "Sample Movie")

    def test_token_host_origin_and_allowlist_enforcement(self) -> None:
        # Missing token -> 403
        req = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/action",
            data=json.dumps({"action": "ApplyAudio", "volume": 50, "muted": False}).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with self.assertRaises(urllib.error.HTTPError) as ctx:
            urllib.request.urlopen(req)
        self.assertEqual(ctx.exception.code, 403)
        ctx.exception.close()

        # DNS-rebinding Host header -> 403
        code, _ = self._post_action(
            {"action": "ApplyAudio", "volume": 50},
            extra_headers={"Host": f"evil.com:{self.port}"},
        )
        self.assertEqual(code, 403)

        # Foreign Origin header -> 403
        code, _ = self._post_action(
            {"action": "ApplyAudio", "volume": 50},
            extra_headers={"Origin": "http://evil.com"},
        )
        self.assertEqual(code, 403)

        # Arbitrary shell command -> 403
        code, _ = self._post_action({"action": "LaunchCommand", "command": "rm -rf /tmp/nonexistent"})
        self.assertEqual(code, 403)

        # Arbitrary media path outside library/media_dir -> 403
        code, _ = self._post_action({"action": "PlayMedia", "command": "/etc/passwd"})
        self.assertEqual(code, 403)

        # Non-numeric / boolean volume -> 400
        code, _ = self._post_action({"action": "ApplyAudio", "volume": "abc"})
        self.assertEqual(code, 400)
        code, _ = self._post_action({"action": "ApplyAudio", "volume": True})
        self.assertEqual(code, 400)

    def test_allowed_media_uses_sqlite_resume_and_private_socket(self) -> None:
        code, body = self._post_action(
            {"action": "PlayMedia", "title": "Sample Movie", "command": "/tmp/sample.mkv"}
        )
        self.assertEqual(code, 200)
        self.assertTrue(body["ok"])
        status = str(body["status"])
        self.assertIn("--start=+120", status)
        self.assertIn(str(self.cfg.mpv_socket_path()), status)
        self.assertNotIn("/tmp/blood-tv-mpv.sock", status)


if __name__ == "__main__":
    unittest.main()
