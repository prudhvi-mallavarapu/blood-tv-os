#!/usr/bin/env bash
set -euo pipefail

# Blood TV OS — Debian/Ubuntu Host & Appliance Dependency Setup (x86-64 / arm64)
if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo $0" >&2
  exit 1
fi

apt-get update
apt-get install -y --no-install-recommends \
  clang \
  pkg-config \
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
  seatd

echo "System packages installed."
echo "Next: install wgpu-native v29 headers/lib into /usr/local/{include/webgpu,lib} and run ldconfig."
