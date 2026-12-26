#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Wayland Kiosk Session Launcher
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export WLR_NO_HARDWARE_CURSORS=1
export BLOOD_TV_DB="${BLOOD_TV_DB:-/var/lib/blood-tv-os/library.db}"
export BLOOD_TV_MEDIA_DIR="${BLOOD_TV_MEDIA_DIR:-/mnt/media}"

mkdir -p "$(dirname "$BLOOD_TV_DB")"

# Prefer GPU UI shell when built; fall back to host runner.
APP_BIN="${BLOOD_TV_UI_BIN:-/usr/local/bin/blood-tv-ui}"
if [[ ! -x "$APP_BIN" ]]; then
  APP_BIN="/usr/local/bin/blood-tv-host"
fi

exec cage -s -- "$APP_BIN"
