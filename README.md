# Blood TV OS

A fast, ad-free, native-GPU **10-foot Smart TV OS & appliance shell** built in **Blood** on top of minimal **Linux (`glibc`) + Wayland**.

## Workspace Structure

```text
blood-tv-os/
  workspace.blood          # Blood 0.0.23 workspace (members + capability grants)
  tv_core/                 # Pure Blood (caps: []): 10-foot focus engine, catalog, mpv IPC codec, evdev/CEC keymap
  tv_storage/              # SQLite persistence (sql + sql.sqlite / bsqlite) for media library & settings
  tv_host/                 # Native Linux host binary: media scanner, mpv/system runner, C23 CEC shim, interactive shell
  tv_ui/                   # Native GPU 10-foot TV Launcher (pkg/ui + pkg/motion)
  appliance/               # Wayland kiosk session (cage), systemd service unit, Debian/Ubuntu setup script
  docs/                    # Architecture, approaches, phased plan, and engineering learnings
```

## Build, Test & Run

```sh
# Check all 4 workspace packages
blood check

# Run tests (tv_core also runs cleanly on --engine vm)
blood test tv_core
blood test tv_core --engine vm
blood test tv_storage
blood test tv_host

# Build & run the native host binary
blood build tv_host.main -o target/blood-tv-host
./target/blood-tv-host
printf "down\nright\nok\nok\nb\nq\n" | ./target/blood-tv-host --interactive
```

## Installing Blood TV OS

### Interactive Installer (Desktop App or Kiosk Appliance)

```sh
# Guided interactive installer (choose Desktop App or TV Kiosk Appliance)
./install.sh

# Non-interactive user-local desktop app install (no sudo required)
./install.sh --mode desktop --scope user --yes

# Dedicated TV kiosk appliance install (cage + systemd, service disabled until enabled)
sudo ./install.sh --mode kiosk --with-deps --yes

# Uninstall
./uninstall.sh --scope user
```

### Debian / Ubuntu `.deb` Package

```sh
./packaging/build-deb.sh
sudo apt install ./target/blood-tv-os_0.1.0_$(dpkg --print-architecture).deb
blood-tv-os --desktop
```

## Documentation Map

- [ARCHITECTURE.md](docs/ARCHITECTURE.md) — System layers, process boundaries, focus engine, and comparison vs. LG webOS.
- [APPROACHES.md](docs/APPROACHES.md) — Evaluated technical options and locked architectural decisions with rationale.
- [PLAN.md](docs/PLAN.md) — Phased implementation roadmap, milestones, and exit gates.
- [LEARNINGS.md](docs/LEARNINGS.md) — Environment audit, Blood `v0.0.23` & `pkg/ui` constraints, and implementation learnings.
- [BENCHMARKS.md](docs/BENCHMARKS.md) — Capabilities comparison and rough footprint/performance figures vs. existing TV platforms.
