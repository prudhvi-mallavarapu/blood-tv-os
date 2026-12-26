#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Debian/Ubuntu Dependency Setup (x86-64 / arm64)
PROFILE="kiosk"
for arg in "$@"; do
  case "$arg" in
    --desktop) PROFILE="desktop" ;;
    --kiosk) PROFILE="kiosk" ;;
    -h|--help)
      echo "Usage: sudo $0 [--desktop | --kiosk]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo $0 $*" >&2
  exit 1
fi

apt-get update

if [[ "$PROFILE" == "desktop" ]]; then
  apt-get install -y --no-install-recommends \
    python3 \
    mpv \
    pipewire \
    wireplumber \
    cec-utils \
    desktop-file-utils \
    whiptail
  echo "Desktop runtime packages installed."
  exit 0
fi

apt-get install -y --no-install-recommends \
  clang \
  pkg-config \
  python3 \
  libwayland-dev \
  libxkbcommon-dev \
  libxcb1-dev \
  libxcb-randr0-dev \
  libfreetype-dev \
  libharfbuzz-dev \
  libfontconfig-dev \
  libdbus-1-dev \
  mesa-vulkan-drivers \
  vulkan-tools \
  cage \
  mpv \
  libmpv-dev \
  libcec-dev \
  cec-utils \
  pipewire \
  wireplumber \
  network-manager \
  bluez \
  seatd \
  desktop-file-utils \
  whiptail

echo "Kiosk & build packages installed."
echo "Optional (for native tv_ui): install wgpu-native v29 headers/lib into /usr/local/{include/webgpu,lib} and run ldconfig."
