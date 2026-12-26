# Engineering Learnings & Environment Audit

Append-only log of verified facts, toolchain behaviors, gotchas, and environment findings for **Blood TV OS**.

---

## 2026-12-26 — Initial Environment & Toolchain Audit

### 1. Installed Toolchain & Host Libraries (Verified on This Machine)
- **Blood compiler:** `blood 0.0.23 (#304e45c1, store vintage #ce5d0f30)` at `/home/prudhvi/.blood/bin/blood`.
- **C/C++ & Wayland tools:**
  - `clang` `21.1.8` (`/home/prudhvi/.local/bin/clang`)
  - `wayland-scanner` (`/usr/bin/wayland-scanner`)
- **Installed `pkg-config` libraries:**
  - `wayland-client` `1.24.0`
  - `xkbcommon` `1.13.1`
  - `freetype2` `26.5.20`
  - `harfbuzz` `12.3.2`
  - `fontconfig` `2.17.1`
  - `xcb` `1.17.0`
- **Vulkan ICDs present (`/usr/share/vulkan/icd.d/`):** `intel_icd.json`, `intel_hasvk_icd.json`, `radeon_icd.json`, `nouveau_icd.json`, `lvp_icd.json` (Mesa lavapipe software fallback), `asahi_icd.json`, `freedreno_icd.json`, `virtio_icd.json`, `gfxstream_vk_icd.json`.
- **Missing on host (needed before live window / media / CEC phases):**
  - `wgpu-native` v29 (`/usr/local/include/webgpu/webgpu.h` and `/usr/local/lib/libwgpu_native.so`)
  - `xcb-randr` (`libxcb-randr0-dev`)
  - `dbus-1` (`libdbus-1-dev`)
  - `mpv` / `libmpv` (`mpv`, `libmpv-dev`)
  - `libcec` (`libcec-dev`)
  - `cage` (Wayland single-app kiosk compositor)

### 2. Blood `v0.0.23` Platform & Safety Constraints
*(From `/home/prudhvi/.blood/toolchains/v0.0.23/README.md`)*
- Blood is **early pre-alpha** with no backward-compatibility guarantees before 1.0.
- Built-in cryptography and TLS are marked **unaudited — do not use in production** (prefer OS-level TLS / `mpv` / `curl` / tested system services for external HTTPS if security-sensitive).
- Supported Linux targets require **`glibc 2.27+`** (`x86-64` Haswell/Zen+ or `arm64` Graviton2/Raspberry Pi 5+, or `BLOOD_CPU=generic` for older CPUs). This rules out `musl`-based Alpine for native Blood binaries.

### 3. `pkg/ui` Architecture & Linux Host Gotchas
*(From `/home/prudhvi/projects/bloodshot/pkg/ui/AGENTS.md`, `pkg/ui/linux/AGENTS.md`, and `pkg/ui/README.md`)*
- **Headless testing is first-class:** `ui.FakeShell`, `ui.OutlineText`, and `ui.Tape` allow full deterministic testing of layout, animations, focus, and input routing without a display server or `wgpu-native`.
- **Silent optional linking on Linux:** In `pkg/ui/package.blood`, Linux libs (`wayland-client`, `xkbcommon`, `xcb`, `xcb-randr`, `wgpu_native`, `harfbuzz`, `fontconfig`, `freetype`, `dbus-1`) are marked `optional=` and guarded by `__has_include`. Builds succeed even if headers are missing, and `ui.run` simply returns exit code `2` at runtime if a window cannot open.
- **Dependency manifest trap:** `allow_callbacks` (required by `ui` for `blood_ui_live_relayout_cb`) is **refused on `.Path` dependencies**; it is only accepted on `.Blood` or `.Git` dependencies with `allow_ffi: true` (or inside a shared workspace).
- **Linux host feature gaps vs. macOS:**
  - `Style.glass` is macOS-only (`UI_CAP_GLASS` is unset on Linux).
  - AT-SPI accessibility is off by default (`UI_LINUX_A11Y_ENABLED = 0`).
  - Wayland lacks `text-input-unstable-v3` IME, and horizontal wheel scroll is dropped on Wayland/X11.
  - Native desktop shells deliver only left-button pointer events; keyboard/D-pad events arrive cleanly.
  - Modifier normalization: on Linux, `Ctrl` arrives mapped to `Cmd` (bit 0) and `Super` to `Ctrl` (bit 3) (`ui.engine.mac_mods`).
- **UI performance & layout rules:**
  - `ui.StyleId` is **frame-scoped** (4-byte handle) — never cache it across rebuilds; reuse `ui.Style` instead.
  - `ui.VList.from` takes item heights in `1/64`-pt list units (`ui.engine.units(pt)`); `v.list` ignores `Box.gap`.
  - `Style.overlay: true` defaults `blocks_input: true` — ideal for modal settings drawers and power menus.
  - `warm_frames` enforces `@budget(max_heap_allocs: 0)` at runtime — keep per-frame draw paths allocation-light.
- **Wayland Layer Shell support:** `ui.Window.open_layer` supports `zwlr_layer_shell_v1` (`FloatingPanel`, `OverlayHud`) on wlroots compositors (e.g., Sway/`cage`-like environments if needed), falling back to `xdg-shell` otherwise.

### 4. Smart TV Domain Constraints (vs. LG webOS)
- **DRM boundary:** Open Linux lacks hardware-certified Widevine L1 / PlayReady TEE integration for commercial 4K streaming apps (Netflix, Disney+, Prime Video). Focus the product on local/NAS media, Jellyfin/Plex, IPTV, YouTube/web wrappers, emulators, and home automation.
- **TV hardware boundary:** Since this runs over HDMI rather than on the TV's internal SoC, HDMI-CEC (`libcec`) is the primary bridge for TV remote control and TV power/input switching.

### 5. Compiler & Workspace Findings (`blood 0.0.23` Phase 0)
- **`blood` C FFI compilation uses `-fno-gnu-inline-asm`:** When compiling `c_sources`, `blood 0.0.23` invokes Clang with `-fno-gnu-inline-asm`. Because upstream `pkg/ui/linux/ui_linux.h` emits ELF `.deplibs` via `__asm__`, `blood build` / `blood test` on a package linking `ui`'s Linux C host fails at the C compile step (`error: GNU-style inline assembly is disabled`), even though `blood check` passes cleanly.
- **Architectural response:** Split the workspace into:
  - `tv_core` (`caps: []`, zero C FFI) — all TV OS state, focus engine, catalog, IPC codecs, and tests run natively AND on `--engine vm` via `blood test`.
  - `tv_ui` — `pkg/ui` GPU launcher verified by `blood check` (ready for native linking once `ui_linux.h` drops `__asm__` or a custom C host is used).
  - `tv_host` — runnable native Linux executable (custom `-fno-gnu-inline-asm`-clean C23 FFI + SQLite/IPC/process runner) that executes today.

### 6. Implementation Learnings (Phases 1–4)
- **Preferred-column focus memory (`preferred_col`):** Tracking a persistent `preferred_col` on `FocusState` updated only by `Left`/`Right` gives natural 10-foot rail navigation: moving `Down` into a shorter rail clamps to `len - 1`, and moving `Up` back into a longer rail restores the original column cleanly.
- **Blood `0.0.23` language & stdlib details observed while building:**
  - Conditional enum matching uses `if expr is .Some(x) { ... }` (not `if let`).
  - `needs { ... }` must precede `fails { ... }` in function signatures.
  - `sql` raises `sql.Error`, and `str` has no `+` operator (use string interpolation `"${a}${b}"` or `push`).
  - Transitive capability grants (`Grant { via: ["sql.sqlite", "bsqlite"], caps: [.Clock, .Fs, .Stdio] }`) live in `workspace.blood`, while `extern service` is provided directly (`provide { CecBridge }`) without a `layer` wrapper.
  - Custom C23 FFI (`tv_host/cec_shim.c`) compiles cleanly under `-std=c23 -Wall -Wextra -Werror` with `#if __has_include(<libcec/cecc.h>)` and zero `__asm__`, enabling stub mode on dev hosts without `libcec-dev`.
  - `ui.Color` uses struct literal `ui.Color { r, g, b, a }` (no `ui.Color.rgb` helper), and `v.row_ix` / `v.col_ix` take `(ix, box)` without a string key argument.
  - **Responsive layout rebuilds:** Calling `v.width()` / `v.height()` sets `reads_viewport = true` so `pkg/ui` automatically triggers resize rebuilds on screen/window size changes (unlike `v.vp()`, which reads size without marking viewport-dependent).



