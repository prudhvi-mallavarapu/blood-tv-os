#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Uninstaller

MODE="all"
SCOPE=""
PREFIX=""
KIOSK_USER="tv"
PURGE=0
NON_INTERACTIVE=0
DRY_RUN=0

usage() {
  cat <<EOF
Blood TV OS Uninstaller

Usage: $(basename "$0") [OPTIONS]
  --mode desktop|kiosk|all  What to remove (default: all)
  --scope user|system|all   Target ~/.local, /usr/local, or both
  --prefix PATH             Custom install prefix
  --user USERNAME           Kiosk service user if --purge removes user state
  --purge                   Also remove SQLite database and env config files
  --yes, --non-interactive  Do not prompt for confirmation
  --dry-run                 Print planned removals without modifying files
  -h, --help                Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="${2:-}"; shift 2 ;;
    --scope) SCOPE="${2:-}"; shift 2 ;;
    --prefix) PREFIX="${2:-}"; shift 2 ;;
    --user) KIOSK_USER="${2:-}"; shift 2 ;;
    --purge) PURGE=1; shift ;;
    --yes|--non-interactive) NON_INTERACTIVE=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

run_cmd() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

remove_path() {
  local p="$1"
  if [[ -e "$p" || -L "$p" ]]; then
    run_cmd rm -rf "$p"
  fi
}

if [[ "$PREFIX" == "/" ]]; then
  echo "Refusing unsafe --prefix '/'" >&2
  exit 2
fi

if [[ -z "$SCOPE" ]]; then
  if [[ -n "$PREFIX" ]]; then
    SCOPE="custom"
  elif [[ "${EUID}" -eq 0 ]]; then
    SCOPE="system"
  else
    SCOPE="user"
  fi
fi

if [[ "$NON_INTERACTIVE" -eq 0 && "$DRY_RUN" -eq 0 && -t 0 ]]; then
  printf "Uninstall Blood TV OS (mode=%s, scope=%s, purge=%s)? [y/N]: " "$MODE" "$SCOPE" "$PURGE"
  read -r ans
  case "$ans" in
    y|Y|yes|YES) ;;
    *) echo "Cancelled."; exit 0 ;;
  esac
fi

remove_prefix() {
  local pfx="$1"
  echo "==> Removing Blood TV OS files from $pfx..."
  remove_path "$pfx/bin/blood-tv-os"
  remove_path "$pfx/bin/blood-tv-host"
  remove_path "$pfx/bin/blood-tv-ui"
  remove_path "$pfx/bin/blood-tv-session.sh"
  remove_path "$pfx/lib/blood-tv-os"
  remove_path "$pfx/share/blood-tv-os"
  remove_path "$pfx/share/applications/blood-tv-os.desktop"
  remove_path "$pfx/share/icons/hicolor/scalable/apps/blood-tv-os.svg"

  if [[ "$DRY_RUN" -eq 0 && -d "$pfx/share/applications" ]]; then
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$pfx/share/applications" >/dev/null 2>&1 || true
  fi
}

if [[ -n "$PREFIX" ]]; then
  remove_prefix "$PREFIX"
else
  if [[ "$SCOPE" == "user" || "$SCOPE" == "all" ]]; then
    remove_prefix "$HOME/.local"
  fi
  if [[ "$SCOPE" == "system" || "$SCOPE" == "all" ]]; then
    if [[ "${EUID}" -ne 0 && "$DRY_RUN" -eq 0 ]]; then
      echo "Skipping system prefix /usr/local (run with sudo to remove system files)." >&2
    else
      remove_prefix "/usr/local"
    fi
  fi
fi

if [[ "$MODE" == "kiosk" || "$MODE" == "all" ]]; then
  if [[ "${EUID}" -eq 0 || "$DRY_RUN" -eq 1 ]]; then
    if command -v systemctl >/dev/null 2>&1 && [[ -f /etc/systemd/system/blood-tv-os.service ]]; then
      run_cmd systemctl disable --now blood-tv-os.service || true
    fi
    remove_path "/etc/systemd/system/blood-tv-os.service"
    if command -v systemctl >/dev/null 2>&1; then
      run_cmd systemctl daemon-reload || true
    fi
  fi
fi

if [[ "$PURGE" -eq 1 ]]; then
  if [[ "$SCOPE" == "user" || "$SCOPE" == "all" || -n "$PREFIX" ]]; then
    remove_path "${XDG_CONFIG_HOME:-$HOME/.config}/blood-tv-os"
    remove_path "${XDG_DATA_HOME:-$HOME/.local/share}/blood-tv-os"
    remove_path "${XDG_CACHE_HOME:-$HOME/.cache}/blood-tv-os"
  fi
  if [[ ("$SCOPE" == "system" || "$SCOPE" == "all") && ("${EUID}" -eq 0 || "$DRY_RUN" -eq 1) ]]; then
    remove_path "/etc/blood-tv-os"
    remove_path "/var/lib/blood-tv-os"
  fi
fi

echo "==> Uninstall complete."
