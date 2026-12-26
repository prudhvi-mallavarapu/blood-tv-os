#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Dual-Mode Installer (Desktop App & Kiosk Appliance)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MODE=""
SCOPE=""
PREFIX=""
MEDIA_DIR=""
KIOSK_USER="tv"
WITH_DEPS=0
SKIP_BUILD=0
ENABLE_SERVICE=0
NON_INTERACTIVE=0
DRY_RUN=0

usage() {
  cat <<EOF
Blood TV OS Installer

Usage: $(basename "$0") [OPTIONS]
  --mode desktop|kiosk     Installation mode (default: interactive prompt or desktop)
  --scope user|system      Install to ~/.local (user) or /usr/local (system)
  --prefix PATH            Custom install prefix (overrides --scope)
  --media-dir PATH         Default media library directory
  --user USERNAME          Linux user for kiosk systemd service (default: tv)
  --with-deps              Install apt dependencies (requires root)
  --skip-build             Install existing prebuilt binaries/wasm without invoking blood
  --enable-service         Enable & start blood-tv-os.service in kiosk mode
  --yes, --non-interactive Skip interactive prompts and accept defaults/flags
  --dry-run                Print planned actions without modifying the system
  -h, --help               Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="${2:-}"; shift 2 ;;
    --scope) SCOPE="${2:-}"; shift 2 ;;
    --prefix) PREFIX="${2:-}"; shift 2 ;;
    --media-dir) MEDIA_DIR="${2:-}"; shift 2 ;;
    --user) KIOSK_USER="${2:-}"; shift 2 ;;
    --with-deps) WITH_DEPS=1; shift ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --enable-service) ENABLE_SERVICE=1; shift ;;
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

write_file_content() {
  local dest="$1"
  local mode_perm="$2"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] write $dest (mode $mode_perm)"
    cat >/dev/null
  else
    mkdir -p "$(dirname "$dest")"
    cat >"$dest"
    chmod "$mode_perm" "$dest"
  fi
}

can_use_whiptail() {
  [[ "$NON_INTERACTIVE" -eq 0 && -t 0 && -t 1 ]] && command -v whiptail >/dev/null 2>&1
}

run_wizard() {
  if can_use_whiptail; then
    if [[ -z "$MODE" ]]; then
      MODE="$(whiptail --title "Blood TV OS Installer" --menu \
        "Choose installation mode:" 14 68 2 \
        "desktop" "Desktop App (app menu shortcut + isolated TV window)" \
        "kiosk" "TV Kiosk Appliance (cage Wayland + systemd on tty1)" \
        3>&1 1>&2 2>&3)" || exit 1
    fi

    if [[ -z "$SCOPE" && -z "$PREFIX" ]]; then
      if [[ "$MODE" == "kiosk" || "${EUID}" -eq 0 ]]; then
        SCOPE="system"
      else
        SCOPE="$(whiptail --title "Install Scope" --menu \
          "Where should Blood TV OS be installed?" 13 66 2 \
          "user" "Current user only (~/.local, no sudo needed)" \
          "system" "System-wide (/usr/local, requires sudo)" \
          3>&1 1>&2 2>&3)" || exit 1
      fi
    fi

    if [[ -z "$MEDIA_DIR" ]]; then
      local default_media="$HOME/Videos"
      [[ "$MODE" == "kiosk" || "$SCOPE" == "system" ]] && default_media="/mnt/media"
      MEDIA_DIR="$(whiptail --title "Media Library Directory" --inputbox \
        "Enter default media folder to scan:" 10 64 "$default_media" \
        3>&1 1>&2 2>&3)" || exit 1
    fi

    if [[ "${EUID}" -eq 0 && "$WITH_DEPS" -eq 0 ]]; then
      if whiptail --title "System Dependencies" --yesno \
        "Install/verify apt runtime packages (mpv, pipewire, cage, etc.)?" 9 64; then
        WITH_DEPS=1
      fi
    fi

    if [[ "$MODE" == "kiosk" && "$ENABLE_SERVICE" -eq 0 ]]; then
      if whiptail --title "Kiosk Boot Service" --defaultno --yesno \
        "Enable blood-tv-os.service on tty1 immediately? (Takes over tty1)" 10 66; then
        ENABLE_SERVICE=1
      fi
    fi
    return
  fi

  # Plain terminal prompt fallback
  if [[ -z "$MODE" ]]; then
    printf "Install mode [1=desktop (default), 2=kiosk]: "
    read -r ans
    case "$ans" in
      2|kiosk) MODE="kiosk" ;;
      *) MODE="desktop" ;;
    esac
  fi

  if [[ -z "$SCOPE" && -z "$PREFIX" ]]; then
    if [[ "$MODE" == "kiosk" || "${EUID}" -eq 0 ]]; then
      SCOPE="system"
    else
      printf "Install scope [1=user (~/.local, default), 2=system (/usr/local)]: "
      read -r ans
      case "$ans" in
        2|system) SCOPE="system" ;;
        *) SCOPE="user" ;;
      esac
    fi
  fi

  if [[ -z "$MEDIA_DIR" ]]; then
    local default_media="$HOME/Videos"
    [[ "$MODE" == "kiosk" || "$SCOPE" == "system" ]] && default_media="/mnt/media"
    printf "Media library directory [%s]: " "$default_media"
    read -r ans
    MEDIA_DIR="${ans:-$default_media}"
  fi
}

if [[ "$NON_INTERACTIVE" -eq 0 && -t 0 && -t 1 ]]; then
  run_wizard
fi

MODE="${MODE:-desktop}"
if [[ "$MODE" != "desktop" && "$MODE" != "kiosk" ]]; then
  echo "Invalid --mode '$MODE' (expected desktop or kiosk)" >&2
  exit 2
fi

if [[ -z "$SCOPE" ]]; then
  if [[ "$MODE" == "kiosk" || "${EUID}" -eq 0 ]]; then
    SCOPE="system"
  else
    SCOPE="user"
  fi
fi

if [[ "$SCOPE" != "user" && "$SCOPE" != "system" ]]; then
  echo "Invalid --scope '$SCOPE' (expected user or system)" >&2
  exit 2
fi

if [[ -z "$PREFIX" ]]; then
  if [[ "$SCOPE" == "system" ]]; then
    PREFIX="/usr/local"
  else
    PREFIX="$HOME/.local"
  fi
fi

if [[ "$PREFIX" == "/" ]]; then
  echo "Refusing unsafe --prefix '/'" >&2
  exit 2
fi

if [[ -z "$MEDIA_DIR" ]]; then
  if [[ "$MODE" == "kiosk" || "$SCOPE" == "system" ]]; then
    MEDIA_DIR="/mnt/media"
  else
    MEDIA_DIR="$HOME/Videos"
  fi
fi

if [[ "$MODE" == "kiosk" && "${EUID}" -ne 0 && "$DRY_RUN" -eq 0 ]]; then
  echo "Kiosk mode installs systemd units and system users. Re-run with sudo (or use --dry-run)." >&2
  exit 1
fi

if [[ "$SCOPE" == "system" && "${EUID}" -ne 0 && "$DRY_RUN" -eq 0 && ! -w "$PREFIX" ]]; then
  echo "System install to '$PREFIX' requires root privileges. Re-run with sudo or use --scope user." >&2
  exit 1
fi

echo "==> Blood TV OS Installer"
echo "    mode      : $MODE"
echo "    scope     : $SCOPE"
echo "    prefix    : $PREFIX"
echo "    media dir : $MEDIA_DIR"
echo "    dry-run   : $DRY_RUN"

# Step 1: Optional system dependency installation
if [[ "$WITH_DEPS" -eq 1 ]]; then
  if [[ "${EUID}" -ne 0 && "$DRY_RUN" -eq 0 ]]; then
    echo "--with-deps requires root privileges (run with sudo)." >&2
    exit 1
  fi
  run_cmd "$ROOT_DIR/appliance/install-deps.sh" "--$MODE"
fi

# Step 2: Build artifacts when blood toolchain is present
HOST_BIN="$ROOT_DIR/target/blood-tv-host"
UI_BIN="$ROOT_DIR/target/blood-tv-ui"
WASM_FILE="$ROOT_DIR/tv_web/web/tv_core.wasm"

if [[ "$SKIP_BUILD" -eq 0 ]] && command -v blood >/dev/null 2>&1; then
  echo "==> Building blood-tv-host..."
  run_cmd mkdir -p "$ROOT_DIR/target"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] (cd $ROOT_DIR && blood build tv_host.main --release -o target/blood-tv-host)"
  else
    (cd "$ROOT_DIR" && blood build tv_host.main --release -o target/blood-tv-host)
  fi

  if command -v wasm-ld >/dev/null 2>&1; then
    echo "==> Building tv_core.wasm..."
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[dry-run] (cd $ROOT_DIR && blood build tv_web.b_tv_root --target wasm32-unknown-unknown --emit cdylib --opt 3 -o tv_web/web/tv_core.wasm)"
    else
      (cd "$ROOT_DIR" && blood build tv_web.b_tv_root --target wasm32-unknown-unknown --emit cdylib --opt 3 -o tv_web/web/tv_core.wasm) || \
        echo "Warning: wasm rebuild failed; keeping existing tv_core.wasm." >&2
    fi
  fi

  if [[ -f /usr/local/include/webgpu/webgpu.h ]]; then
    echo "==> Attempting native blood-tv-ui build..."
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[dry-run] (cd $ROOT_DIR && blood build tv_ui.main --release -o target/blood-tv-ui)"
    else
      if ! (cd "$ROOT_DIR" && blood build tv_ui.main --release -o target/blood-tv-ui); then
        echo "Note: native tv_ui build did not complete; hybrid tv_host + tv_web runtime will be used."
      fi
    fi
  fi
fi

if [[ "$DRY_RUN" -eq 0 ]]; then
  if [[ ! -x "$HOST_BIN" ]]; then
    echo "Missing built host binary at $HOST_BIN (run without --skip-build with blood on PATH)." >&2
    exit 1
  fi
  if [[ ! -f "$WASM_FILE" ]]; then
    echo "Missing tv_web Wasm bundle at $WASM_FILE." >&2
    exit 1
  fi
fi

# Step 3: Install binaries, bridge, and web assets
BIN_DIR="$PREFIX/bin"
LIB_DIR="$PREFIX/lib/blood-tv-os"
SHARE_DIR="$PREFIX/share/blood-tv-os"
WEB_SHARE_DIR="$SHARE_DIR/web"
APPS_DIR="$PREFIX/share/applications"
ICON_DIR="$PREFIX/share/icons/hicolor/scalable/apps"

run_cmd mkdir -p "$BIN_DIR" "$LIB_DIR" "$WEB_SHARE_DIR" "$APPS_DIR" "$ICON_DIR"
run_cmd install -m 0755 "$HOST_BIN" "$BIN_DIR/blood-tv-host"
run_cmd install -m 0755 "$ROOT_DIR/appliance/blood-tv-launch.sh" "$BIN_DIR/blood-tv-os"
run_cmd install -m 0755 "$ROOT_DIR/appliance/blood-tv-bridge.py" "$LIB_DIR/blood-tv-bridge.py"
run_cmd install -m 0644 "$ROOT_DIR/tv_web/web/index.html" "$WEB_SHARE_DIR/index.html"
run_cmd install -m 0644 "$ROOT_DIR/tv_web/web/app.js" "$WEB_SHARE_DIR/app.js"
run_cmd install -m 0644 "$ROOT_DIR/tv_web/web/tv_core.wasm" "$WEB_SHARE_DIR/tv_core.wasm"
run_cmd install -m 0644 "$ROOT_DIR/packaging/desktop/blood-tv-os.svg" "$ICON_DIR/blood-tv-os.svg"

if [[ -x "$UI_BIN" ]]; then
  run_cmd install -m 0755 "$UI_BIN" "$BIN_DIR/blood-tv-ui"
fi

# Write desktop entry with explicit Exec path when installed to a custom/user prefix
EXEC_BIN="blood-tv-os"
if [[ "$PREFIX" != "/usr" && "$PREFIX" != "/usr/local" ]]; then
  EXEC_BIN="$BIN_DIR/blood-tv-os"
fi
awk -v exec_val="${EXEC_BIN} --desktop --live" \
  '/^Exec=/ { print "Exec=" exec_val; next } { print }' \
  "$ROOT_DIR/packaging/desktop/blood-tv-os.desktop" | write_file_content "$APPS_DIR/blood-tv-os.desktop" 0644

# Step 4: Configure environment & database paths
if [[ "$SCOPE" == "system" ]]; then
  ENV_FILE="/etc/blood-tv-os/env"
  DB_PATH="/var/lib/blood-tv-os/library.db"
  run_cmd mkdir -p /var/lib/blood-tv-os "$MEDIA_DIR"
else
  ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/blood-tv-os/env"
  DB_PATH="${XDG_DATA_HOME:-$HOME/.local/share}/blood-tv-os/library.db"
  run_cmd mkdir -p "$(dirname "$DB_PATH")" "$MEDIA_DIR"
fi

if [[ ! -f "$ENV_FILE" ]]; then
  if [[ "$SCOPE" == "system" && "$MODE" == "desktop" ]]; then
    cat <<EOF | write_file_content "$ENV_FILE" 0644
# System-wide desktop defaults (per-user DB remains ~/.local/share/blood-tv-os/library.db)
# BLOOD_TV_DB=$DB_PATH
BLOOD_TV_MEDIA_DIR=$MEDIA_DIR
BLOOD_TV_LIVE=1
EOF
  else
    cat <<EOF | write_file_content "$ENV_FILE" 0644
BLOOD_TV_DB=$DB_PATH
BLOOD_TV_MEDIA_DIR=$MEDIA_DIR
BLOOD_TV_LIVE=1
EOF
  fi
else
  echo "==> Keeping existing configuration file: $ENV_FILE"
fi

# Step 5: Kiosk Appliance systemd + cage setup
if [[ "$MODE" == "kiosk" ]]; then
  if ! id -u "$KIOSK_USER" >/dev/null 2>&1; then
    echo "==> Creating system user '$KIOSK_USER'..."
    SUPP_GROUPS=()
    for grp in video audio render input; do
      if getent group "$grp" >/dev/null 2>&1; then
        SUPP_GROUPS+=("$grp")
      fi
    done
    if [[ "${#SUPP_GROUPS[@]}" -gt 0 ]]; then
      GROUPS_CSV="$(IFS=,; echo "${SUPP_GROUPS[*]}")"
      run_cmd useradd -m -s /bin/bash -G "$GROUPS_CSV" "$KIOSK_USER"
    else
      run_cmd useradd -m -s /bin/bash "$KIOSK_USER"
    fi
  fi
  run_cmd chown -R "$KIOSK_USER:$KIOSK_USER" /var/lib/blood-tv-os
  run_cmd install -m 0755 "$ROOT_DIR/appliance/blood-tv-session.sh" "$BIN_DIR/blood-tv-session.sh"

  awk -v usr="$KIOSK_USER" -v exec_start="$BIN_DIR/blood-tv-session.sh" '
    /^User=/ { print "User=" usr; next }
    /^Group=/ { print "Group=" usr; next }
    /^ExecStart=/ { print "ExecStart=" exec_start; next }
    { print }
  ' "$ROOT_DIR/appliance/blood-tv-os.service" | write_file_content "/etc/systemd/system/blood-tv-os.service" 0644

  if command -v systemctl >/dev/null 2>&1; then
    run_cmd systemctl daemon-reload
    if [[ "$ENABLE_SERVICE" -eq 1 ]]; then
      run_cmd systemctl enable --now blood-tv-os.service
    fi
  fi
fi

# Refresh desktop/icon caches best-effort
if [[ "$DRY_RUN" -eq 0 ]]; then
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS_DIR" >/dev/null 2>&1 || true
  command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -t "$PREFIX/share/icons/hicolor" >/dev/null 2>&1 || true
fi

RUNTIME_KIND="hybrid (blood-tv-host + tv_web Wasm)"
if [[ -x "$BIN_DIR/blood-tv-ui" ]] || [[ "$DRY_RUN" -eq 1 && -x "$UI_BIN" ]]; then
  RUNTIME_KIND="native GPU (blood-tv-ui)"
fi

echo ""
echo "==> Blood TV OS installation complete!"
echo "    Runtime   : $RUNTIME_KIND"
echo "    Launcher  : $BIN_DIR/blood-tv-os"
echo "    Config    : $ENV_FILE"
echo "    Desktop   : $APPS_DIR/blood-tv-os.desktop"
if [[ "$MODE" == "kiosk" ]]; then
  echo "    Systemd   : /etc/systemd/system/blood-tv-os.service (enabled=$ENABLE_SERVICE)"
  if [[ "$ENABLE_SERVICE" -eq 0 ]]; then
    echo "    To enable kiosk boot later: sudo systemctl enable --now blood-tv-os.service"
  fi
fi
echo "    Launch now: $BIN_DIR/blood-tv-os --desktop"
