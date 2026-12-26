# Build Plan — Blood TV OS

> **Rule:** Every phase has an explicit exit gate. Do not advance until the current phase's checks (`blood check`, `blood test`, `blood lint`, and live smoke verification) pass.

---

## Phase 0: Environment & Project Skeleton
**Goal:** Verify the toolchain, native Linux `ui` dependencies, and a minimal compiling Blood package.

1. **Install missing host dev dependencies (for live Linux `ui` rendering):**
   - Install `wgpu-native` v29 headers + `libwgpu_native.so` into `/usr/local/{include/webgpu,lib}` (verify `ldconfig`).
   - Install `libxcb-randr0-dev`, `libdbus-1-dev`, `mpv`, `libmpv-dev`, `libcec-dev`, and `cage` (Wayland kiosk compositor).
   - Verify a Vulkan ICD works (hardware GPU or Mesa `lavapipe`).
2. **Initialize `blood-tv-os` Blood package/workspace:**
   - Decide dependency linkage for `pkg/ui`, `pkg/motion`, `pkg/bsqlite` (respecting the `allow_callbacks` vs `.Path` rule).
   - Verify `blood check` + `blood test` pass on a hello-world window & headless `FakeShell` test.

**Exit Gate:** `blood test` passes headless `FakeShell` test AND `ui` opens a dark fullscreen window on Wayland/X11.

---

## Phase 1: 10-Foot TV Kernel & Launcher UI (Headless + Desktop)
**Goal:** Build the core Blood TV shell and verify D-pad navigation deterministically before integrating external media/hardware.

1. **TV Design Tokens & Layout Grid:**
   - 10-foot safe-area margins (overscan padding), large typography scale, high-contrast focus ring + spring scale (`pkg/motion`).
   - Sections: Top status bar (clock, network/BT badges, settings icon) + Hero spotlight banner + Horizontal content/app rails (`ui.VList`).
2. **Pure-Blood Spatial Focus Engine:**
   - Directional navigation (`Up`, `Down`, `Left`, `Right`, `Select`, `Back`, `Home`).
   - Per-rail memory (returning to a rail restores its last focused card).
   - Modal/overlay focus stack (push on modal open, restore exact card on `Back`).
3. **Headless Test Suite (`ui.FakeShell` + `ui.Tape`):**
   - Replay scripted D-pad sequences (`Right x3 -> Down -> Select -> Back`) and assert focus IDs, scroll offsets, and zero layout/clipping lint errors (`ui.lint_layout`).

**Exit Gate:** All focus/navigation/layout tests pass headlessly via `blood test`; interactive 60fps launcher runs in a desktop window controlled purely by keyboard arrow keys + Enter + Esc.

---

## Phase 2: Media Playback, Library (`bsqlite`) & App Launching
**Goal:** Turn the launcher into a functional home media & app shell.

1. **Local Media Scanner & Persistence (`bsqlite`):**
   - Scan configured local/mounted NAS folders for video files.
   - Store titles, durations, thumbnails/posters, and resume positions in `bsqlite`.
2. **`mpv` Process Controller (JSON IPC over Unix Socket):**
   - Launch `mpv` fullscreen on media selection; stream play/pause/seek/stop/time-pos updates over `Shell.fd`.
   - Save playback resume position back to `bsqlite` on pause/exit.
   - Handle `mpv` exit/crash gracefully and restore focus to the TV launcher.
3. **App Launcher Registry:**
   - Configurable tiles for external targets: RetroArch, YouTube/web kiosk (Chromium `--kiosk`), Jellyfin Web/Client, Terminal/Diagnostics.
   - Process supervisor ensures child app exits cleanly return focus to the Blood TV shell.

**Exit Gate:** Select a movie in Blood UI -> plays smoothly in `mpv` with hardware decode -> exit mid-way -> resume timestamp saved in `bsqlite` and shown in UI.

---

## Phase 3: TV Hardware, Remotes (CEC/evdev) & System Settings
**Goal:** Control the OS from the couch without a mouse or desktop keyboard.

1. **Remote Control Input:**
   - Map standard Linux media/remote keys (`KEY_UP/DOWN/LEFT/RIGHT/ENTER/BACK/PLAYPAUSE/VOLUME*`) in `pkg/ui`.
   - Build thin C FFI shim (or helper) for `libcec` so the TV's own remote works over HDMI-CEC (including TV power-on / `ActiveSource`).
2. **System Settings Drawer (Overlay Layer):**
   - Wi-Fi scan/connect (`nmcli` / DBus).
   - Bluetooth remote/headphone pairing (`bluetoothctl` / BlueZ).
   - Display resolution & refresh rate switching (24Hz/50Hz/60Hz) + audio output device selection (`wpctl` / PipeWire).
   - Power menu (Sleep, Reboot, Shutdown).

**Exit Gate:** Entire OS—boot, Wi-Fi setup, browsing, playback, volume, exit—can be operated end-to-end using only a TV remote / D-pad.

---

## Phase 4: Appliance Boot Image (`cage` + `systemd`)
**Goal:** Boot hardware directly into Blood TV OS with zero desktop chrome.

1. **Kiosk Session Setup:**
   - `systemd` autologin service launching `cage -- /usr/local/bin/blood-tv-os`.
   - Custom Plymouth / silent boot splash, auto-mount NAS shares, watchdog restart if shell crashes.
2. **Target Packaging:**
   - Reproducible setup script / image recipe for `x86-64` mini-PC and **Raspberry Pi 5 (`arm64`)**.
   - Backup/restore for `bsqlite` state and config.

**Exit Gate:** Cold power-on of target device boots directly into the Blood TV OS home screen in a few seconds and plays 1080p/4K local media smoothly via TV remote.
