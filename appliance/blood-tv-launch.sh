#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Unified Runtime Launcher (Desktop App & Kiosk Appliance)

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
BIN_DIR="$(dirname "$SCRIPT_PATH")"
PREFIX_DIR="$(dirname "$BIN_DIR")"

# Safely parse BLOOD_TV_* key=value pairs without evaluating shell syntax.
load_env_file() {
  local f="$1"
  [[ -f "$f" ]] || return 0
  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" =~ ^(BLOOD_TV_[A-Z0-9_]+)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    val="${BASH_REMATCH[2]}"
    val="${val%\"}"
    val="${val#\"}"
    val="${val%\'}"
    val="${val#\'}"
    export "$key=$val"
  done < "$f"
}

load_env_file "/etc/blood-tv-os/env"
load_env_file "${XDG_CONFIG_HOME:-$HOME/.config}/blood-tv-os/env"

MODE="${BLOOD_TV_MODE:-desktop}"
LIVE="${BLOOD_TV_LIVE:-1}"
CLI_ONLY=0

usage() {
  cat <<EOF
Blood TV OS Launcher

Usage: $(basename "$0") [OPTIONS]
  --desktop     Launch in isolated desktop app window (default)
  --kiosk       Launch in fullscreen kiosk mode
  --cli         Launch terminal interactive host runner (blood-tv-host --interactive)
  --live        Enable live mpv/wpctl/system command execution (default)
  --dry-run     Simulate playback/system actions safely
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --desktop) MODE="desktop"; shift ;;
    --kiosk) MODE="kiosk"; shift ;;
    --cli) CLI_ONLY=1; shift ;;
    --live) LIVE="1"; shift ;;
    --dry-run) LIVE="0"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

find_first_file() {
  local p
  for p in "$@"; do
    if [[ -n "$p" && -e "$p" ]]; then
      printf '%s\n' "$p"
      return 0
    fi
  done
  return 1
}

UI_BIN="${BLOOD_TV_UI_BIN:-}"
if [[ -z "$UI_BIN" ]]; then
  UI_BIN="$(find_first_file "$BIN_DIR/blood-tv-ui" "/usr/local/bin/blood-tv-ui" "/usr/bin/blood-tv-ui" || true)"
fi

HOST_BIN="${BLOOD_TV_HOST_BIN:-}"
if [[ -z "$HOST_BIN" ]]; then
  HOST_BIN="$(find_first_file "$BIN_DIR/blood-tv-host" "/usr/local/bin/blood-tv-host" "/usr/bin/blood-tv-host" || true)"
fi

BRIDGE_PY="${BLOOD_TV_BRIDGE_PY:-}"
if [[ -z "$BRIDGE_PY" ]]; then
  BRIDGE_PY="$(find_first_file \
    "$PREFIX_DIR/lib/blood-tv-os/blood-tv-bridge.py" \
    "/usr/local/lib/blood-tv-os/blood-tv-bridge.py" \
    "/usr/lib/blood-tv-os/blood-tv-bridge.py" \
    "$PREFIX_DIR/appliance/blood-tv-bridge.py" || true)"
fi

WEB_DIR="${BLOOD_TV_WEB_DIR:-}"
if [[ -z "$WEB_DIR" ]]; then
  WEB_DIR="$(find_first_file \
    "$PREFIX_DIR/share/blood-tv-os/web" \
    "/usr/local/share/blood-tv-os/web" \
    "/usr/share/blood-tv-os/web" \
    "$PREFIX_DIR/tv_web/web" || true)"
fi

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/blood-tv-os"
DB_PATH="${BLOOD_TV_DB:-$DATA_HOME/library.db}"
MEDIA_DIR="${BLOOD_TV_MEDIA_DIR:-$HOME/Videos}"

# If DB_PATH points to a non-writable system path (e.g., /var/lib/blood-tv-os on a desktop user run),
# fall back to the user's XDG data directory.
DB_PARENT="$(dirname "$DB_PATH")"
if ! mkdir -p "$DB_PARENT" 2>/dev/null || [[ ! -w "$DB_PARENT" ]]; then
  DB_PATH="$DATA_HOME/library.db"
  mkdir -p "$DATA_HOME"
fi

if [[ "$CLI_ONLY" -eq 1 ]]; then
  if [[ -z "$HOST_BIN" || ! -x "$HOST_BIN" ]]; then
    echo "blood-tv-host binary not found." >&2
    exit 1
  fi
  args=(--interactive --db "$DB_PATH")
  if [[ -d "$MEDIA_DIR" ]]; then args+=(--scan "$MEDIA_DIR"); fi
  if [[ "$LIVE" == "1" ]]; then args+=(--live); fi
  exec "$HOST_BIN" "${args[@]}"
fi

# Prefer native GPU UI binary when built and executable.
if [[ -n "$UI_BIN" && -x "$UI_BIN" ]]; then
  exec "$UI_BIN"
fi

# Hybrid runtime: local Python bridge + browser app/kiosk window over tv_web Wasm UI.
pick_browser() {
  local b
  for b in chromium chromium-browser google-chrome brave-browser microsoft-edge firefox; do
    if command -v "$b" >/dev/null 2>&1; then
      printf '%s\n' "$b"
      return 0
    fi
  done
  return 1
}

BROWSER_BIN="${BLOOD_TV_BROWSER:-$(pick_browser || true)}"

if [[ -n "$BRIDGE_PY" && -f "$BRIDGE_PY" && -n "$WEB_DIR" && -f "$WEB_DIR/index.html" && -n "$BROWSER_BIN" ]] && command -v python3 >/dev/null 2>&1; then
  RUNTIME_DIR="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/blood-tv-os.XXXXXX")"
  chmod 700 "$RUNTIME_DIR"
  PORT_FILE="$RUNTIME_DIR/port"
  # Isolate browser profile per session so concurrent launches do not single-instance exit and kill the bridge.
  PROFILE_DIR="$RUNTIME_DIR/profile"
  mkdir -p "$PROFILE_DIR"

  bridge_args=(
    "$BRIDGE_PY"
    --web-dir "$WEB_DIR"
    --db "$DB_PATH"
    --runtime-dir "$RUNTIME_DIR"
    --port-file "$PORT_FILE"
  )
  if [[ -n "$HOST_BIN" && -x "$HOST_BIN" ]]; then
    bridge_args+=(--host-bin "$HOST_BIN")
  fi
  if [[ -d "$MEDIA_DIR" ]]; then
    bridge_args+=(--media-dir "$MEDIA_DIR")
  fi
  if [[ "$LIVE" == "1" ]]; then
    bridge_args+=(--live)
  fi

  python3 "${bridge_args[@]}" &
  BRIDGE_PID=$!

  cleanup() {
    if kill -0 "$BRIDGE_PID" >/dev/null 2>&1; then
      kill "$BRIDGE_PID" >/dev/null 2>&1 || true
      wait "$BRIDGE_PID" >/dev/null 2>&1 || true
    fi
    rm -rf "$RUNTIME_DIR"
  }
  trap cleanup EXIT INT TERM

  for _ in $(seq 1 50); do
    if [[ -s "$PORT_FILE" ]]; then break; fi
    sleep 0.1
  done

  if [[ ! -s "$PORT_FILE" ]]; then
    echo "Failed to start blood-tv-bridge.py" >&2
    exit 1
  fi

  PORT="$(tr -d '[:space:]' < "$PORT_FILE")"
  URL="http://127.0.0.1:${PORT}/"
  BROWSER_NAME="$(basename "$BROWSER_BIN")"

  case "$BROWSER_NAME" in
    firefox)
      if [[ "$MODE" == "kiosk" ]]; then
        "$BROWSER_BIN" --kiosk --no-remote -profile "$PROFILE_DIR" "$URL"
      else
        "$BROWSER_BIN" --new-window --no-remote -profile "$PROFILE_DIR" "$URL"
      fi
      ;;
    *)
      browser_flags=(
        "--user-data-dir=$PROFILE_DIR"
        "--no-first-run"
        "--no-default-browser-check"
        "--disable-extensions"
        "--disable-background-networking"
        "--disable-features=Translate"
      )
      if [[ "$MODE" == "kiosk" ]]; then
        browser_flags+=("--kiosk" "--noerrdialogs" "--disable-infobars" "$URL")
      else
        browser_flags+=("--app=$URL" "--window-size=1280,720")
      fi
      "$BROWSER_BIN" "${browser_flags[@]}"
      ;;
  esac
  exit 0
fi

# Final fallback: interactive terminal host runner.
if [[ -n "$HOST_BIN" && -x "$HOST_BIN" ]]; then
  args=(--interactive --db "$DB_PATH")
  if [[ -d "$MEDIA_DIR" ]]; then args+=(--scan "$MEDIA_DIR"); fi
  if [[ "$LIVE" == "1" ]]; then args+=(--live); fi
  exec "$HOST_BIN" "${args[@]}"
fi

echo "No runnable Blood TV OS runtime found (checked blood-tv-ui, tv_web+browser, and blood-tv-host)." >&2
exit 1
