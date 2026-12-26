#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Wayland Kiosk Session Launcher
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export WLR_NO_HARDWARE_CURSORS=1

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

export BLOOD_TV_DB="${BLOOD_TV_DB:-/var/lib/blood-tv-os/library.db}"
export BLOOD_TV_MEDIA_DIR="${BLOOD_TV_MEDIA_DIR:-/mnt/media}"

mkdir -p "$(dirname "$BLOOD_TV_DB")"

# Prefer unified blood-tv-os launcher (handles blood-tv-ui, hybrid tv_web, or blood-tv-host).
APP_BIN="${BLOOD_TV_BIN:-}"
if [[ -z "$APP_BIN" ]]; then
  for candidate in /usr/local/bin/blood-tv-os /usr/bin/blood-tv-os /usr/local/bin/blood-tv-ui /usr/local/bin/blood-tv-host; do
    if [[ -x "$candidate" ]]; then
      APP_BIN="$candidate"
      break
    fi
  done
fi

if [[ -z "$APP_BIN" ]]; then
  echo "Blood TV OS binary not found in /usr/local/bin or /usr/bin" >&2
  exit 1
fi

if [[ "$(basename "$APP_BIN")" == "blood-tv-os" ]]; then
  exec cage -s -- "$APP_BIN" --kiosk --live
fi

exec cage -s -- "$APP_BIN"
