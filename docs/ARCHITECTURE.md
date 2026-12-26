# Architecture — Blood TV OS

## 1. System Stack Overview

```text
+-------------------------------------------------------------------+
|                     Blood TV Shell (Native Binary)                |
|  - 10-foot Launcher & Rails   - Spatial D-pad Focus Engine        |
|  - Media Browser (bsqlite)    - System Settings & OSD Overlays    |
|  - App / Process Supervisor   - Spring Motion (pkg/motion)        |
+-------------------------------------------------------------------+
|              pkg/ui (Retained Layout + GPU Encoder)               |
|         Wayland Client (xdg-shell / layer-shell) + wgpu/Vulkan    |
+--------------------+------------------------+---------------------+
|  Media Engine      |  Input / Remote Bridge |  System Services    |
|  mpv (IPC / FFI)   |  evdev + libcec        |  NetworkManager     |
|  VA-API / V4L2     |  BT HID / IR / CEC     |  BlueZ / PipeWire   |
+--------------------+------------------------+---------------------+
|         Wayland Kiosk Compositor (cage / wlroots) + Mesa Vulkan   |
+-------------------------------------------------------------------+
|         Minimal Linux (glibc 2.27+, systemd, kernel drivers)      |
+-------------------------------------------------------------------+
```

## 2. Core Subsystems

### A. Display & Windowing (`pkg/ui` + Wayland)
- **Compositor:** Single-app Wayland kiosk compositor (`cage`) in appliance mode; standard Wayland/X11 window during desktop development.
- **UI Engine:** Blood's `pkg/ui` renders directly via `wgpu-native` (Vulkan) and HarfBuzz/FreeType/Fontconfig (`pkg/ui/linux`).
- **Two-Layer Rendering & Overlays:** Base layer for the home/rail/library UI; `Style.overlay: true` (`blocks_input: true`) for volume HUD, quick settings drawer, power menu, and playback OSD.
- **Virtualization:** Large media rails and catalogs use `ui.VList.from` (`1/64`-pt units via `ui.engine.units(pt)`) so 1,000+ posters stay bounded in layout/memory.

### B. 10-Foot Spatial Focus Engine (Pure Blood, Headless-Testable)
Because `pkg/ui` is desktop-first (pointer + Tab/key routing), TV navigation requires a dedicated pure-Blood focus module:
- **Focus Tree / Registry:** Tracks focusable widgets with logical `(group/rail, row, col)` coordinates and/or bounding rects.
- **Directional Resolution (`Up`, `Down`, `Left`, `Right`):**
  - Within a horizontal rail: `Left`/`Right` steps items; `Up`/`Down` moves between rails while remembering each rail's last-focused column (or nearest x-overlap).
  - Within grids: nearest aligned neighbor in the travel cone.
- **Focus Stack (Back Navigation):** Pushing modals/sub-screens saves the prior focus ID; pressing `Back`/`Escape` pops the screen and restores focus via `cmds.focus(id)`.
- **Key Routing:** Uses `v.on_key` / `v.key` / `v.on_input` to map `Arrow*`, `Enter`/`Space`, `Escape`/`Backspace`, and media keys (`XF86Audio*`, `XF86Back`, etc.) uniformly.
- **Deterministic Verification:** Tested headlessly via `ui.FakeShell` + `ui.Tape` before running on live Vulkan/Wayland.

### C. Event Loop & External FD Multiplexing (`ui.app.Runner` & `ui.app.Shell`)
- `pkg/ui/app` exposes `ui.app.Shell` with `window`, `on_change`, `every`, `at`, `fd`, and `frame`.
- External IPC sockets and device FDs (e.g., `mpv` JSON-IPC Unix socket, `cec-bridge` pipe/socket) plug into `Shell.fd`, waking the Blood state loop without polling.

### D. Media Playback (`mpv` Process + JSON IPC -> Optional `libmpv` Embedding)
- **Phase 1–2 (Process + Unix Socket IPC):** Launch `mpv --idle --input-ipc-server=/run/.../mpv.sock` (Wayland fullscreen window or `--wid`) and control play/pause/seek/audio-track/subtitles/status events from Blood over the JSON IPC socket.
- **Crash Isolation:** If a corrupted video crashes `mpv`, the Blood TV OS shell stays alive and displays a clean error dialog.
- **Future Option:** Embed `libmpv` with `mpv_render_context` into an `ImageId.external` texture if seamless in-UI video thumbnails/PiP are needed.

### E. TV Remote & HDMI-CEC Bridge
- **Direct Input:** Bluetooth remotes and USB FLIRC/IR receivers appear as standard Linux `evdev` keyboards routed by Wayland/xkbcommon straight into `pkg/ui`.
- **HDMI-CEC:** A small C shim (`libcec` via Blood FFI or a tiny companion daemon writing key events to a Unix socket watched by `Shell.fd`) maps TV remote buttons (`SELECT`, `UP/DOWN/LEFT/RIGHT`, `BACK`, `PLAY/PAUSE`, `VOL+/VOL-`) and handles TV power-on/input-switch (`ActiveSource`).

### F. Local State & Persistence (`bsqlite`)
- Store media library metadata, watch progress/resume timestamps, pinned apps, HDMI/audio preferences, and launcher rail order in `bsqlite`.

## 3. Comparison Summary vs. LG webOS

| Layer | LG webOS | Blood TV OS |
|---|---|---|
| Base | Custom Linux (Yocto) | Minimal Linux (`glibc`) + `cage` |
| UI Runtime | Chromium / Enact (JS/HTML) | Native Blood `pkg/ui` (Vulkan/`wgpu`) |
| IPC / Bus | Luna Service Bus (LS2) | Blood `ui.app.Shell` + Unix sockets / DBus |
| Video | Proprietary SoC media pipeline | `mpv` + VA-API / V4L2 hardware decode |
| Apps / DRM | LG Content Store + Widevine L1 | Local/NAS/Jellyfin/Web/Emulators (no L1 DRM) |
| Control | Closed, ad-supported | 100% open, zero ads, instant native UI |
