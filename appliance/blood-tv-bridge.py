#!/usr/bin/env python3
"""Local loopback HTTP bridge and static server for Blood TV OS hybrid runtime."""

from __future__ import annotations

import argparse
import functools
import hmac
import http.server
import json
import os
import secrets
import shlex
import shutil
import signal
import sqlite3
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path
from typing import Any


ALLOWED_ACTIONS = {
    "PlayMedia",
    "LaunchCommand",
    "ApplyAudio",
    "Sleep",
    "Reboot",
    "PowerOff",
    "ScanMedia",
}

# Built-in catalog commands from tv_core.default_home() allowed without arbitrary shell execution.
ALLOWED_LAUNCH_COMMANDS = {
    "jellyfin-mpv-shim": ["jellyfin-mpv-shim"],
    "chromium --kiosk https://youtube.com/tv": ["chromium", "--kiosk", "https://youtube.com/tv"],
    "retroarch --fullscreen": ["retroarch", "--fullscreen"],
}

BUILTIN_MEDIA_PATHS = {
    "/media/movies/orbital_horizon.mkv",
    "/media/docs/alpine_transit.mp4",
    "/media/series/deep_current_e03.mkv",
}


class BridgeConfig:
    """Runtime configuration for the Blood TV OS loopback bridge."""

    def __init__(
        self,
        web_dir: Path,
        host_bin: str | None,
        db_path: Path,
        media_dir: Path | None,
        live: bool,
        token: str,
        runtime_dir: Path | None = None,
    ) -> None:
        self.web_dir = web_dir.resolve()
        self.host_bin = host_bin
        self.db_path = db_path
        self.media_dir = media_dir.resolve() if media_dir else None
        self.live = live
        self.token = token
        self._owned_runtime_dir = runtime_dir is None
        self.runtime_dir = (
            runtime_dir
            if runtime_dir is not None
            else Path(tempfile.mkdtemp(prefix="blood-tv-bridge-"))
        )
        os.chmod(self.runtime_dir, 0o700)

    def mpv_socket_path(self) -> Path:
        return self.runtime_dir / "mpv.sock"

    def close(self) -> None:
        if self._owned_runtime_dir:
            shutil.rmtree(self.runtime_dir, ignore_errors=True)


def _parse_int(val: Any, default: int, minimum: int, maximum: int | None = None) -> int:
    """Strictly parse an integer parameter, rejecting booleans and malformed values."""
    if val is None:
        return default
    if isinstance(val, bool) or not isinstance(val, (int, float, str)):
        raise ValueError("Invalid numeric parameter")
    if isinstance(val, float) and not val.is_integer():
        raise ValueError("Non-integer numeric parameter")
    parsed = int(val)
    if parsed < minimum:
        return minimum
    if maximum is not None and parsed > maximum:
        return maximum
    return parsed


def run_host_scan(cfg: BridgeConfig) -> int:
    """Run blood-tv-host to initialize SQLite schema and scan BLOOD_TV_MEDIA_DIR."""
    if not cfg.host_bin or not Path(cfg.host_bin).is_file():
        return 0
    cmd = [cfg.host_bin, "--db", str(cfg.db_path)]
    if cfg.media_dir and cfg.media_dir.is_dir():
        cmd.extend(["--scan", str(cfg.media_dir)])
    try:
        subprocess.run(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=15,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return 0
    return len(read_library(cfg.db_path))


def read_library(db_path: Path) -> list[dict[str, Any]]:
    """Read discovered media rows from SQLite without mutating schema."""
    if not db_path.is_file():
        return []
    try:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=2.0)
    except sqlite3.Error:
        return []
    try:
        rows = conn.execute(
            "SELECT path, title, duration_sec, resume_sec FROM media_library ORDER BY title ASC"
        ).fetchall()
    except sqlite3.Error:
        return []
    finally:
        conn.close()
    return [
        {
            "path": str(row[0]),
            "title": str(row[1]),
            "duration_sec": int(row[2]),
            "resume_sec": int(row[3]),
        }
        for row in rows
    ]


def _is_allowed_media_path(cfg: BridgeConfig, raw_path: str) -> tuple[bool, int | None]:
    """Check whether raw_path is a built-in catalog item, registered in SQLite, or inside media_dir."""
    if raw_path in BUILTIN_MEDIA_PATHS:
        return True, None
    for row in read_library(cfg.db_path):
        if row["path"] == raw_path:
            return True, row["resume_sec"]
    if cfg.media_dir and cfg.media_dir.is_dir():
        try:
            resolved = Path(raw_path).resolve()
            if resolved.is_relative_to(cfg.media_dir):
                return True, None
        except OSError:
            return False, None
    return False, None


def _is_allowed_scan_dir(cfg: BridgeConfig, target: Path) -> bool:
    """Restrict scan: commands to configured media_dir or /mnt/media."""
    try:
        resolved = target.resolve()
    except OSError:
        return False
    allowed_roots = [Path("/mnt/media")]
    if cfg.media_dir:
        allowed_roots.append(cfg.media_dir)
    return any(resolved == root or resolved.is_relative_to(root) for root in allowed_roots)


def dispatch_action(cfg: BridgeConfig, payload: dict[str, Any]) -> tuple[int, dict[str, Any]]:
    """Validate and execute or dry-run a TV shell action."""
    action = payload.get("action")
    if not isinstance(action, str) or action not in ALLOWED_ACTIONS:
        return 400, {"ok": False, "error": f"Unsupported action: {action!r}"}

    title = str(payload.get("title") or "")
    command = payload.get("command")
    if command is not None and not isinstance(command, str):
        return 400, {"ok": False, "error": "Invalid command parameter"}
    command_str = command or ""

    try:
        resume_sec = _parse_int(payload.get("resume_sec"), 0, minimum=0)
        volume = _parse_int(payload.get("volume"), 35, minimum=0, maximum=100)
    except ValueError as exc:
        return 400, {"ok": False, "error": str(exc)}

    muted_raw = payload.get("muted", False)
    if not isinstance(muted_raw, bool):
        return 400, {"ok": False, "error": "Invalid muted parameter"}
    muted = muted_raw

    if action == "ScanMedia":
        count = run_host_scan(cfg)
        return 200, {
            "ok": True,
            "status": f"Library synced ({count} item(s))",
            "count": count,
        }

    if action == "ApplyAudio":
        mute_flag = "1" if muted else "0"
        if not cfg.live or not shutil.which("wpctl"):
            return 200, {
                "ok": True,
                "status": f"[dry-run] wpctl set-volume @DEFAULT_AUDIO_SINK@ {volume}% (muted={muted})",
            }
        try:
            subprocess.run(
                ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{volume}%"],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5,
            )
            subprocess.run(
                ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", mute_flag],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5,
            )
            return 200, {"ok": True, "status": f"Audio updated ({volume}%, muted={muted})"}
        except (OSError, subprocess.SubprocessError) as exc:
            return 500, {"ok": False, "status": f"Audio update failed: {exc}"}

    if action == "PlayMedia":
        if not command_str:
            return 400, {"ok": False, "error": "Missing media command/path"}
        allowed, db_resume = _is_allowed_media_path(cfg, command_str)
        if not allowed:
            return 403, {"ok": False, "error": "Media path is not in library or media directory"}
        if resume_sec == 0 and db_resume:
            resume_sec = db_resume

        mpv_args = [
            "mpv",
            "--fullscreen",
            "--keep-open=no",
            "--hwdec=auto-safe",
            f"--input-ipc-server={cfg.mpv_socket_path()}",
        ]
        if resume_sec > 0:
            mpv_args.append(f"--start=+{resume_sec}")
        mpv_args.append(command_str)
        if not cfg.live or not shutil.which("mpv"):
            return 200, {"ok": True, "status": f"[dry-run] {shlex.join(mpv_args)}"}
        if not Path(command_str).is_file():
            return 200, {"ok": True, "status": f"Media file not found on disk: {command_str}"}
        try:
            subprocess.Popen(
                mpv_args,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return 200, {"ok": True, "status": f"Playing {title or command_str} in mpv"}
        except OSError as exc:
            return 500, {"ok": False, "status": f"Failed to start mpv: {exc}"}

    if action == "LaunchCommand":
        if not command_str:
            return 400, {"ok": False, "error": "Missing command"}
        if command_str.startswith("cec:"):
            if command_str not in {"cec:hdmi1", "cec:hdmi2", "cec:hdmi3", "cec:hdmi4"}:
                return 403, {"ok": False, "error": "Unsupported CEC source"}
            msg = f"Switched HDMI CEC input: {title}" if cfg.live else f"[dry-run] cec-active-source: {command_str}"
            return 200, {"ok": True, "status": msg}
        if command_str.startswith("scan:"):
            target_dir = Path(command_str.split("scan:", 1)[1])
            if not _is_allowed_scan_dir(cfg, target_dir):
                return 403, {"ok": False, "error": "Scan path is outside configured media directory"}
            if target_dir.is_dir():
                cfg.media_dir = target_dir.resolve()
                count = run_host_scan(cfg)
                return 200, {"ok": True, "status": f"Scanned {target_dir} ({count} item(s))"}
            return 200, {"ok": True, "status": f"Media source ready: {target_dir}"}
        if command_str == "diagnostics":
            count = len(read_library(cfg.db_path))
            return 200, {
                "ok": True,
                "status": f"Diagnostics OK (mpv={bool(shutil.which('mpv'))}, db_items={count})",
            }
        argv = ALLOWED_LAUNCH_COMMANDS.get(command_str)
        if argv is None:
            return 403, {"ok": False, "error": "Command is not in the launcher allowlist"}
        if not cfg.live:
            return 200, {"ok": True, "status": f"[dry-run] launch: {command_str}"}
        try:
            subprocess.Popen(
                argv,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return 200, {"ok": True, "status": f"Launched {title or command_str}"}
        except OSError as exc:
            return 500, {"ok": False, "status": f"Launch failed: {exc}"}

    power_verbs = {
        "Sleep": ("suspend", "Sleeping"),
        "Reboot": ("reboot", "Rebooting"),
        "PowerOff": ("poweroff", "Powering off"),
    }
    verb, label = power_verbs[action]
    if not cfg.live or not shutil.which("systemctl"):
        return 200, {"ok": True, "status": f"[dry-run] systemctl {verb}"}
    try:
        subprocess.Popen(
            ["systemctl", verb],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return 200, {"ok": True, "status": label}
    except OSError as exc:
        return 500, {"ok": False, "status": f"Power action failed: {exc}"}


class BridgeRequestHandler(http.server.SimpleHTTPRequestHandler):
    """HTTP handler serving tv_web static files and local bridge JSON APIs."""

    server_version = "BloodTVBridge/0.1"

    def __init__(self, *args: Any, cfg: BridgeConfig, **kwargs: Any) -> None:
        self.cfg = cfg
        super().__init__(*args, directory=str(cfg.web_dir), **kwargs)

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        super().end_headers()

    def log_message(self, format: str, *args: Any) -> None:
        return

    def _send_json(self, code: int, body: dict[str, Any]) -> None:
        raw = json.dumps(body).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _valid_host_and_origin(self) -> bool:
        port = int(self.server.server_address[1])
        allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}", "127.0.0.1", "localhost"}
        host_hdr = (self.headers.get("Host") or "").strip().lower()
        if host_hdr not in allowed_hosts:
            return False
        origin_hdr = (self.headers.get("Origin") or "").strip().lower()
        if origin_hdr and origin_hdr not in {f"http://127.0.0.1:{port}", f"http://localhost:{port}"}:
            return False
        return True

    def _authorized(self) -> bool:
        hdr = self.headers.get("X-Blood-TV-Token", "")
        return bool(self.cfg.token) and hmac.compare_digest(hdr, self.cfg.token)

    def do_GET(self) -> None:
        if not self._valid_host_and_origin():
            self._send_json(403, {"ok": False, "error": "Forbidden host"})
            return
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/api/health":
            self._send_json(
                200,
                {
                    "bridge": True,
                    "live": self.cfg.live,
                    "has_mpv": bool(shutil.which("mpv")),
                    "has_wpctl": bool(shutil.which("wpctl")),
                    "host_bin": self.cfg.host_bin or "",
                    "token": self.cfg.token,
                },
            )
            return
        if parsed.path == "/api/library":
            items = read_library(self.cfg.db_path)
            self._send_json(200, {"ok": True, "items": items})
            return
        if parsed.path == "/":
            self.path = "/index.html"
        super().do_GET()

    def do_POST(self) -> None:
        if not self._valid_host_and_origin():
            self._send_json(403, {"ok": False, "error": "Forbidden host or origin"})
            return
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path != "/api/action":
            self._send_json(404, {"ok": False, "error": "Not found"})
            return
        if not self._authorized():
            self._send_json(403, {"ok": False, "error": "Invalid bridge token"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._send_json(400, {"ok": False, "error": "Invalid Content-Length"})
            return
        if length <= 0 or length > 65536:
            self._send_json(400, {"ok": False, "error": "Invalid payload size"})
            return
        raw = self.rfile.read(length)
        try:
            payload = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            self._send_json(400, {"ok": False, "error": "Malformed JSON"})
            return
        if not isinstance(payload, dict):
            self._send_json(400, {"ok": False, "error": "Expected JSON object"})
            return
        code, resp = dispatch_action(self.cfg, payload)
        self._send_json(code, resp)


def create_server(cfg: BridgeConfig, host: str = "127.0.0.1", port: int = 0) -> http.server.ThreadingHTTPServer:
    """Create a configured loopback HTTP server instance."""
    handler = functools.partial(BridgeRequestHandler, cfg=cfg)
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    return http.server.ThreadingHTTPServer((host, port), handler)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Blood TV OS local runtime bridge")
    parser.add_argument("--web-dir", required=True, help="Directory containing index.html, app.js, tv_core.wasm")
    parser.add_argument("--host-bin", default=None, help="Path to blood-tv-host executable")
    parser.add_argument("--db", default="/tmp/blood_tv_os.db", help="Path to SQLite library database")
    parser.add_argument("--media-dir", default="", help="Optional media directory to scan at startup")
    parser.add_argument("--runtime-dir", default="", help="Private 0700 runtime directory for sockets")
    parser.add_argument("--port", type=int, default=0, help="Loopback port (0 = ephemeral)")
    parser.add_argument("--port-file", default="", help="Write chosen port to this file once listening")
    parser.add_argument("--live", action="store_true", help="Execute live mpv/wpctl/app/power commands")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv if argv is not None else sys.argv[1:])
    web_dir = Path(args.web_dir)
    if not (web_dir / "index.html").is_file():
        print(f"Missing web UI assets in {web_dir}", file=sys.stderr)
        return 1

    media_dir = Path(args.media_dir) if args.media_dir else None
    runtime_dir = Path(args.runtime_dir) if args.runtime_dir else None
    cfg = BridgeConfig(
        web_dir=web_dir,
        host_bin=args.host_bin or shutil.which("blood-tv-host"),
        db_path=Path(args.db),
        media_dir=media_dir,
        live=args.live,
        token=secrets.token_hex(16),
        runtime_dir=runtime_dir,
    )
    cfg.db_path.parent.mkdir(parents=True, exist_ok=True)
    run_host_scan(cfg)

    server = create_server(cfg, port=args.port)
    chosen_port = int(server.server_address[1])
    if args.port_file:
        Path(args.port_file).write_text(f"{chosen_port}\n", encoding="utf-8")
    else:
        print(f"http://127.0.0.1:{chosen_port}/", flush=True)

    def handle_sig(_signum: int, _frame: Any) -> None:
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, handle_sig)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        cfg.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
