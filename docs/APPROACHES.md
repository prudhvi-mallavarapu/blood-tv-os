# Technical Approaches & Decisions

This document records the architectural options evaluated before writing code, along with the locked choices and their trade-offs.

---

## Decision 1: OS Foundation — Minimal `glibc` Linux + Wayland vs. Bare-Metal / `musl`

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. Bare-metal kernel in Blood** | Total ownership | Blood targets hosted OSes (`glibc` Linux, macOS, Wasm); zero GPU/Wi-Fi/codec drivers | **Rejected** |
| **B. `musl` Linux (Alpine)** | Very small rootfs | Blood `v0.0.23` Linux targets require `glibc 2.27+` and `ui` needs Vulkan/`wgpu-native`/glibc | **Rejected** |
| **C. Minimal `glibc` Linux (Debian minimal / Buildroot-glibc / Ubuntu base) + `cage` Wayland** | Full mainline GPU/Wi-Fi/BT/codec drivers; supported directly by Blood & `pkg/ui/linux` | Slightly larger base image (~300–500 MB) | **LOCKED** |

---

## Decision 2: UI Toolkit — Blood `pkg/ui` (Native GPU) vs. `ui.web` (Browser Kiosk)

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. `pkg/ui` Native GPU (`wgpu`/Vulkan)** | No browser overhead, deterministic 60/120fps, spring physics (`motion`), headless testing (`FakeShell` + `Tape`) | Requires `wgpu-native` v29 + Vulkan + Wayland/FreeType/HarfBuzz headers on Linux; must build TV spatial focus layer | **LOCKED (Primary)** |
| **B. `ui.web` + Blood Wasm inside Chromium kiosk** | Easier CSS/HTML video embeds & web apps | Extra browser RAM/startup cost; loses pure-native desktop feel | **Fallback / Companion** (launch Chromium only for web apps like YouTube) |

---

## Decision 3: Media Playback — `mpv` IPC Process vs. `libmpv` FFI vs. Custom Decoder

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. Managed `mpv` process + JSON Unix Socket IPC** | Battle-tested codecs & VA-API/V4L2 HDR/audio passthrough; crash-isolated from TV shell; zero C ABI headaches in early milestones | Separate Wayland surface (compositor switches focus cleanly with `cage`); no live video-under-UI PiP without extra work | **LOCKED (Phase 1–2)** |
| **B. `libmpv` via Blood C FFI (`ImageId.external`)** | Video renders directly inside `pkg/ui` scene (translucent OSD, PiP) | More complex FFI (`mpv_render_context` + Vulkan/GL interop); crashes take down shell | **Phase 3+ Upgrade** |
| **C. Custom decoder in Blood** | Pure Blood | Enormous codec/demuxer/DRM/audio-sync scope | **Rejected** |

---

## Decision 4: 10-Foot D-Pad Focus Model

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. Explicit Grid/Rail Graph + Spatial Geometry Fallback** | Deterministic rail memory (moving Up/Down remembers last item in rail), works cleanly with virtualized `VList`, easy to unit-test in `FakeShell` | Requires widgets to register `(rail_id, item_id)` or focus bounds | **LOCKED** |
| **B. Pure geometric bounding-box search only** | Zero manual registration | Fails or feels unpredictable across ragged rails, async-loaded rows, and `VList` virtual items | **Rejected** (use only as fallback inside arbitrary grids) |

---

## Decision 5: TV Remote & HDMI-CEC Integration

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **A. `evdev` (via Wayland) + `libcec` bridge (C FFI or socket daemon)** | Standard IR/BT remotes work automatically via Wayland key events; `libcec` adds TV remote + TV power/input control | Requires `libcec-dev` + CEC adapter (built-in on Pi 5, USB-CEC adapter on x86 mini-PC) | **LOCKED** |
| **B. Custom raw USB/HID driver** | Unnecessary | Reinvents Linux input subsystem | **Rejected** |

---

## Decision 6: Packaging `pkg/ui` Dependency

- **Learning from `pkg/ui/README.md`:** `allow_callbacks` in `package.blood` is **refused on `.Path` dependencies** and only accepted on `.Blood` or `.Git` dependencies with `allow_ffi: true` (or workspace members).
- **Decision:** Keep the TV OS workspace cleanly configured with the pinned `bloodshot`/upstream `ui` package strategy (either workspace member or `.Git`/`.Blood` dependency), verified with `blood check` before building features.
