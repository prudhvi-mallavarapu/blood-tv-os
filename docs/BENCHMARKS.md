# Capabilities & Benchmarks — Blood TV OS vs. Existing Platforms

> **Measurement Note:** Figures for `blood-tv-host` in Section 1 were measured directly on this Linux `x86-64` host (`blood 0.0.23`). Figures for **LG webOS**, **Android TV / Google TV**, **Kodi / LibreELEC**, and **Apple tvOS** are **rough architectural ranges / typical published figures**, not lab benchmarks executed on those devices.

---

## 1. Measured Footprint (`blood-tv-host` on Linux `x86-64`)

Measured on `target/blood-tv-host` (compiled with `blood build tv_host.main`):

| Metric | Measured Value | Notes |
|---|---|---|
| Binary size (`target/blood-tv-host`) | **5.6 MB** (`5,780,790` B sections) | Includes `tv_core`, `tv_storage` (`bsqlite`), `tv_host`, and `cec_shim.c` |
| Source size (`tv_core` + `tv_storage` + `tv_host` + `tv_ui`) | **136 KB** total | `tv_core` 64K, `tv_host` 36K, `tv_ui` 20K, `tv_storage` 16K |
| Shared library deps (`ldd`) | **`libc.so.6`, `libm.so.6`** | Zero Python/JVM/Node/Chromium runtime deps |
| Cold CLI start + SQLite init/query + nav smoke | **~6 ms** | Opens `/tmp/blood_tv_os.db`, runs schema + query + nav, exits |
| Pure-Blood unit tests (`tv_core`, native & VM) | **10 / 10 passed** | Focus engine, `mpv` IPC codec, `evdev`/CEC keymap |

*(When `tv_ui` is linked with `wgpu-native` v29 + Wayland/Vulkan for GPU rendering, add ~15–25 MB for `libwgpu_native.so` and GPU swapchain/font atlas memory.)*

---

## 2. Capabilities Matrix vs. Existing TV Systems

| Capability | Blood TV OS (Current + Planned GPU Host) | LG webOS (Built-in TV) | Android TV / Google TV | Kodi / LibreELEC | Apple tvOS |
|---|---|---|---|---|---|
| **OS Base** | Minimal `glibc` Linux + `cage` Wayland | Custom Linux (Yocto) | Android (Linux + ART) | Minimal Linux (`LibreELEC`) | Darwin / XNU |
| **UI Runtime** | Native Blood (`pkg/ui` Vulkan/`wgpu`) | Chromium / Enact (JS/HTML) | Java/Kotlin + Compose/Leanback | C++ OpenGL/GLES GUI | SwiftUI / UIKit (Metal) |
| **Cold App / UI Launch** | **Instant (~5–50 ms)** *(est. w/ GPU)* | ~1–3 s (web runtime) | ~0.5–2 s | ~1–2 s | ~0.2–0.8 s |
| **Launcher Idle RAM** | **~20–80 MB** *(est. w/ `wgpu` + `cage`)* | ~250–600 MB | ~400–900 MB | ~150–300 MB | ~150–300 MB |
| **Total OS Image / Rootfs** | **~400–700 MB** *(est. Debian/Buildroot)* | ~2–4 GB (vendor image) | ~4–8 GB | ~250–400 MB | ~3–5 GB |
| **10-Foot Frame Pacing** | **60 / 120 FPS** (`pkg/ui` + `pkg/motion`) | 30–60 FPS (JS GC/layout spikes) | 60 FPS (heavier on low-RAM sticks) | 60 FPS | 60 / 120 FPS |
| **4K HDR Local / NAS Playback** | **Yes** (`mpv` + VA-API / V4L2) | Yes (internal SoC) | Yes (ExoPlayer / Kodi) | Yes (FFmpeg + DRM/KMS) | Yes (AVFoundation / Infuse) |
| **Widevine L1 / 4K Netflix & Disney+** | **No** (open Linux lacks L1 cert) | **Yes** (certified) | **Yes** (on certified boxes) | **No** (L3 / software only) | **Yes** (FairPlay) |
| **YouTube / Jellyfin / Plex / IPTV** | **Yes** (`mpv` / web kiosk / native) | Yes (Store) | Yes (Store) | Yes (Add-ons) | Yes (App Store) |
| **HDMI-CEC & IR/BT Remotes** | **Yes** (`libcec` shim + `evdev`) | Native (incl. Magic Remote) | Native + CEC | Native (`libcec`) | Native (Siri Remote + CEC) |
| **Retro Gaming / Emulators** | **Yes** (RetroArch / native Linux) | Very limited | Yes (Android emulators) | Via add-ons / Batocera | Limited (App Store rules) |
| **Ads & Telemetry** | **Zero (100% yours)** | Ad-supported home screen | Ad-supported home screen | Zero | Low (Apple Store promos) |
| **Customizability / Automation** | **Full** (edit source, Home Assistant, scripts) | Locked down | Launcher replaceable, system locked | High (Python add-ons/skins) | Locked down |

---

## 3. Rough Resource & Latency Benchmarks (Estimated Ranges)

> **Disclaimer:** Columns for third-party systems below are **rough ballpark ranges** for typical living-room hardware (e.g., mid-range Smart TV SoC, Chromecast/Android TV stick, Raspberry Pi 5 / Intel N100 mini-PC, Apple TV 4K) to illustrate architectural scaling differences—not controlled head-to-head lab runs.

| Benchmark | Blood TV OS (Est. on N100 / Pi 5) | LG webOS (Typical TV SoC) | Android TV (Budget/Mid Stick) | LibreELEC / Kodi (Pi 5) | Apple TV 4K |
|---|---|---|---|---|---|
| **Cold Boot to Home Screen** | **4 – 8 s** (systemd + `cage`) | **5 – 12 s** (or <2 s QuickStart+) | **15 – 35 s** | **6 – 12 s** | **8 – 15 s** (usually sleeps) |
| **Home UI Idle RAM (App Only)** | **~25 – 80 MB** | **~300 – 550 MB** | **~350 – 800 MB** | **~150 – 280 MB** | **~150 – 250 MB** |
| **Total System RAM at Idle** | **~220 – 350 MB** | **~1.0 – 1.8 GB** | **~1.2 – 2.5 GB** | **~300 – 450 MB** | **~1.0 – 1.5 GB** |
| **D-pad Key-to-Frame Latency** | **< 16 ms** (1 frame @ 60Hz) | **25 – 80 ms** | **20 – 60 ms** | **16 – 33 ms** | **< 16 ms** |
| **1,000-Tile Scroll Memory** | **O(visible)** via `ui.VList` | Higher (DOM nodes + images) | Moderate (RecyclerView) | Moderate | Low (UICollectionView) |
| **Background Ad/Bloat CPU** | **0%** | **2 – 8%** periodic | **3 – 10%** periodic | **0%** | **< 1%** |
| **4K60 H.265 Decode CPU (HW)** | **< 5 – 12%** (`mpv` VA-API/V4L2) | **< 5%** (dedicated VDEC) | **< 10%** (MediaCodec) | **< 5 – 12%** (V4L2/DRM) | **< 5%** (VideoToolbox) |

---

## 4. Where Blood TV OS Wins vs. Where It Loses

### Where Blood TV OS Wins
1. **Predictable Performance & Tiny Footprint:** Zero JS/DOM engine, zero JVM/ART garbage collection pauses, and `5.6 MB` native binary size (measured for `tv_host`).
2. **Zero Ads, Zero Tracking, Full Control:** No sponsored hero carousels, no forced firmware updates breaking launchers, and native SQLite (`bsqlite`) storage you own locally.
3. **Extensibility on Standard Linux:** Can run `mpv`, RetroArch, Jellyfin, Home Assistant dashboards, Steam/Moonlight, or custom Blood tools side-by-side.
4. **Deterministic Testing:** The entire 10-foot navigation graph, IPC codecs, and keymaps are verified in milliseconds without needing TV hardware attached.

### Where Existing Commercial TV OSes Win
1. **Certified 4K DRM Streaming:** LG webOS, Android TV, and Apple tvOS have hardware Widevine L1 / PlayReady / FairPlay keys required for 4K Dolby Vision Netflix, Prime Video, and Disney+.
2. **Internal TV Hardware Control:** LG webOS directly drives the panel's picture processor, local dimming, tuners, and Magic Remote gyro.
3. **Zero-Setup App Store:** Non-technical users expect one-click official streaming apps without configuring `mpv`, NAS mounts, or `cage`.
