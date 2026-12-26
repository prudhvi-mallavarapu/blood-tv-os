#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Debian/Ubuntu .deb Package Builder

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKIP_BUILD=0
ARCH=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]
  --skip-build     Package existing target/blood-tv-host and tv_web/web/tv_core.wasm
  --arch ARCH      Override Debian architecture (default: dpkg --print-architecture)
  -h, --help       Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-build) SKIP_BUILD=1; shift ;;
    --arch) ARCH="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if ! command -v dpkg-deb >/dev/null 2>&1; then
  echo "dpkg-deb is required to build a .deb package." >&2
  exit 1
fi

if [[ -z "$ARCH" ]]; then
  if command -v dpkg >/dev/null 2>&1; then
    ARCH="$(dpkg --print-architecture)"
  else
    case "$(uname -m)" in
      x86_64) ARCH="amd64" ;;
      aarch64|arm64) ARCH="arm64" ;;
      *) ARCH="$(uname -m)" ;;
    esac
  fi
fi

VERSION="$(sed -nE 's/^[[:space:]]*version:[[:space:]]*"([^"]+)".*/\1/p' "$ROOT_DIR/tv_core/package.blood" | head -n1)"
VERSION="${VERSION:-0.1.0}"

HOST_BIN="$ROOT_DIR/target/blood-tv-host"
UI_BIN="$ROOT_DIR/target/blood-tv-ui"
WASM_FILE="$ROOT_DIR/tv_web/web/tv_core.wasm"

if [[ "$SKIP_BUILD" -eq 0 ]] && command -v blood >/dev/null 2>&1; then
  echo "==> Building blood-tv-host (--release)..."
  mkdir -p "$ROOT_DIR/target"
  (cd "$ROOT_DIR" && blood build tv_host.main --release -o target/blood-tv-host)
  if command -v wasm-ld >/dev/null 2>&1; then
    (cd "$ROOT_DIR" && blood build tv_web.b_tv_root --target wasm32-unknown-unknown --emit cdylib --opt 3 -o tv_web/web/tv_core.wasm) || true
  fi
fi

if [[ ! -x "$HOST_BIN" ]]; then
  echo "Missing $HOST_BIN (build first or pass --skip-build after building)." >&2
  exit 1
fi
if [[ ! -f "$WASM_FILE" ]]; then
  echo "Missing $WASM_FILE." >&2
  exit 1
fi

STAGE_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

PKG_ROOT="$STAGE_DIR/blood-tv-os_${VERSION}_${ARCH}"
mkdir -p \
  "$PKG_ROOT/DEBIAN" \
  "$PKG_ROOT/usr/bin" \
  "$PKG_ROOT/usr/lib/blood-tv-os" \
  "$PKG_ROOT/usr/share/blood-tv-os/web" \
  "$PKG_ROOT/usr/share/applications" \
  "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps" \
  "$PKG_ROOT/lib/systemd/system" \
  "$PKG_ROOT/etc/blood-tv-os"

install -m 0755 "$HOST_BIN" "$PKG_ROOT/usr/bin/blood-tv-host"
install -m 0755 "$ROOT_DIR/appliance/blood-tv-launch.sh" "$PKG_ROOT/usr/bin/blood-tv-os"
install -m 0755 "$ROOT_DIR/appliance/blood-tv-session.sh" "$PKG_ROOT/usr/bin/blood-tv-session.sh"
install -m 0755 "$ROOT_DIR/appliance/blood-tv-bridge.py" "$PKG_ROOT/usr/lib/blood-tv-os/blood-tv-bridge.py"
install -m 0644 "$ROOT_DIR/tv_web/web/index.html" "$PKG_ROOT/usr/share/blood-tv-os/web/index.html"
install -m 0644 "$ROOT_DIR/tv_web/web/app.js" "$PKG_ROOT/usr/share/blood-tv-os/web/app.js"
install -m 0644 "$ROOT_DIR/tv_web/web/tv_core.wasm" "$PKG_ROOT/usr/share/blood-tv-os/web/tv_core.wasm"
install -m 0644 "$ROOT_DIR/packaging/desktop/blood-tv-os.desktop" "$PKG_ROOT/usr/share/applications/blood-tv-os.desktop"
install -m 0644 "$ROOT_DIR/packaging/desktop/blood-tv-os.svg" "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps/blood-tv-os.svg"
install -m 0644 "$ROOT_DIR/packaging/env.example" "$PKG_ROOT/etc/blood-tv-os/env"

if [[ -x "$UI_BIN" ]]; then
  install -m 0755 "$UI_BIN" "$PKG_ROOT/usr/bin/blood-tv-ui"
fi

sed "s|^ExecStart=.*|ExecStart=/usr/bin/blood-tv-session.sh|" \
  "$ROOT_DIR/appliance/blood-tv-os.service" > "$PKG_ROOT/lib/systemd/system/blood-tv-os.service"
chmod 0644 "$PKG_ROOT/lib/systemd/system/blood-tv-os.service"

INSTALLED_KB="$(du -sk "$PKG_ROOT" | awk '{print $1}')"

cat > "$PKG_ROOT/DEBIAN/control" <<EOF
Package: blood-tv-os
Version: $VERSION
Section: video
Priority: optional
Architecture: $ARCH
Installed-Size: $INSTALLED_KB
Depends: python3, libc6
Recommends: mpv, wireplumber | pipewire-bin
Suggests: cage, cec-utils, google-chrome-stable | chromium | firefox
Maintainer: Blood TV OS Maintainers <dev@blood-lang.org>
Description: Fast, ad-free 10-foot Smart TV shell and media launcher
 Blood TV OS provides a 10-foot D-pad launcher, SQLite media library
 scanner, mpv hardware playback integration, PipeWire volume control,
 and an optional cage Wayland kiosk session.
EOF

cat > "$PKG_ROOT/DEBIAN/conffiles" <<EOF
/etc/blood-tv-os/env
EOF

cat > "$PKG_ROOT/DEBIAN/postinst" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

mkdir -p /var/lib/blood-tv-os
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
  systemctl daemon-reload >/dev/null 2>&1 || true
fi

echo "Blood TV OS installed. Launch from your app menu or run: blood-tv-os --desktop"
echo "Optional kiosk boot mode: create user 'tv' and run: sudo systemctl enable --now blood-tv-os.service"
EOF
chmod 0755 "$PKG_ROOT/DEBIAN/postinst"

cat > "$PKG_ROOT/DEBIAN/prerm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "remove" || "${1:-}" == "purge" ]]; then
  if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
    if systemctl is-active --quiet blood-tv-os.service; then
      systemctl stop blood-tv-os.service || true
    fi
    if systemctl is-enabled --quiet blood-tv-os.service; then
      systemctl disable blood-tv-os.service || true
    fi
  fi
fi
EOF
chmod 0755 "$PKG_ROOT/DEBIAN/prerm"

cat > "$PKG_ROOT/DEBIAN/postrm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
  systemctl daemon-reload >/dev/null 2>&1 || true
fi
if [[ "${1:-}" == "purge" ]]; then
  rm -rf /var/lib/blood-tv-os /etc/blood-tv-os
fi
EOF
chmod 0755 "$PKG_ROOT/DEBIAN/postrm"

mkdir -p "$ROOT_DIR/target"
OUT_DEB="$ROOT_DIR/target/blood-tv-os_${VERSION}_${ARCH}.deb"
dpkg-deb --build --root-owner-group "$PKG_ROOT" "$OUT_DEB"
echo "==> Built Debian package: $OUT_DEB"
