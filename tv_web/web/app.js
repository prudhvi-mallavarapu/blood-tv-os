const DIR = {
  Up: 0,
  Down: 1,
  Left: 2,
  Right: 3,
  Select: 4,
  Back: 5,
  Home: 6,
};

const TARGET = {
  TopBar: 0,
  Hero: 1,
  Tile: 2,
  Modal: 3,
};

const ACTION = {
  0: null,
  1: "PlayMedia",
  2: "LaunchCommand",
  3: "ApplyAudio",
  4: "Sleep",
  5: "Reboot",
  6: "PowerOff",
};

const ICONS = {
  tv: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="5" width="20" height="13" rx="3"/><path d="M8 21h8M12 18v3"/></svg>`,
  search: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>`,
  settings: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.84 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>`,
  power: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04"/></svg>`,
  play: `<svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><polygon points="6,4 20,12 6,20"/></svg>`,
  film: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 4v16M17 4v16M3 12h18"/></svg>`,
  app: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/></svg>`,
  game: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="7" width="20" height="11" rx="5"/><path d="M6 12h4M8 10v4M15 11h.01M18 13h.01"/></svg>`,
  terminal: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 17 10 11 4 5"/><line x1="12" y1="19" x2="20" y2="19"/></svg>`,
  input: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="7" width="18" height="10" rx="2"/><path d="M7 12h10"/></svg>`,
  folder: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/></svg>`,
};

function rgbHex(u) {
  return "#" + (u >>> 0).toString(16).padStart(6, "0");
}

function rgbaHex(u, alpha) {
  const n = u >>> 0;
  const r = (n >> 16) & 0xff;
  const g = (n >> 8) & 0xff;
  const b = n & 0xff;
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function esc(s) {
  return String(s)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function formatClock() {
  const d = new Date();
  return d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
}

function formatDisplayShort(mode) {
  if (mode.startsWith("3840x2160")) return "4K · 60Hz";
  if (mode.startsWith("1920x1080")) return "1080p · 60Hz";
  return mode;
}

function tileIcon(t) {
  if (t.kind === "Media") return ICONS.film;
  if (t.badge === "GAME") return ICONS.game;
  if (t.badge === "SYS") return ICONS.terminal;
  if (t.badge === "SMB") return ICONS.folder;
  if (t.kind === "Input") return ICONS.input;
  return ICONS.app;
}

async function boot() {
  const res = await fetch("./tv_core.wasm");
  const bytes = await res.arrayBuffer();
  const { instance } = await WebAssembly.instantiate(bytes, {});
  const ex = instance.exports;
  if (typeof ex.__wasm_call_ctors === "function") ex.__wasm_call_ctors();

  const STATE_U32S = 24;
  const OUT_BYTES = 65536;
  const LIB_CAP = 32768;
  const stPtr = ex.blood_alloc(STATE_U32S * 4, 16) >>> 0;
  const outPtr = ex.blood_alloc(OUT_BYTES, 16) >>> 0;
  const libPtr = ex.blood_alloc(LIB_CAP, 16) >>> 0;

  ex.b_tv_init(stPtr, STATE_U32S);

  let libByteLen = 0;
  let toast = "";
  let toastTimer = null;
  let bridge = null;

  const root = document.getElementById("app");
  root.innerHTML = `
    <div class="topbar" id="tv-topbar"></div>
    <div class="body-scroll" id="tv-scroll">
      <div id="tv-hero"></div>
      <div class="rails" id="tv-rails"></div>
    </div>
    <div class="footer-bar" id="tv-footer"></div>
    <div id="tv-overlay"></div>
  `;

  const topbarEl = document.getElementById("tv-topbar");
  const scrollEl = document.getElementById("tv-scroll");
  const heroWrapEl = document.getElementById("tv-hero");
  const railsEl = document.getElementById("tv-rails");
  const footerEl = document.getElementById("tv-footer");
  const overlayEl = document.getElementById("tv-overlay");

  function showToast(msg) {
    toast = msg;
    if (toastTimer) clearTimeout(toastTimer);
    if (msg) {
      toastTimer = setTimeout(() => {
        toast = "";
        render();
      }, 4500);
    }
  }

  function encodeLibraryTsv(items) {
    const clean = (v) => String(v || "").replace(/[\t\r\n]+/g, " ").trim();
    const enc = new TextEncoder();
    const chunks = [];
    let total = 0;
    const limit = Math.min(items.length, 200);
    for (let i = 0; i < limit; i += 1) {
      const it = items[i];
      const row = `${clean(it.title)}\t${clean(it.path)}\t${Number(it.duration_sec) || 0}\t${Number(it.resume_sec) || 0}`;
      const rowBytes = enc.encode(chunks.length > 0 ? `\n${row}` : row);
      if (total + rowBytes.length > LIB_CAP) break;
      chunks.push(rowBytes);
      total += rowBytes.length;
    }
    const view = new Uint8Array(ex.memory.buffer, libPtr, total);
    let offset = 0;
    for (const chunk of chunks) {
      view.set(chunk, offset);
      offset += chunk.length;
    }
    libByteLen = total;
  }

  async function refreshLibrary() {
    if (!bridge) return;
    try {
      const libRes = await fetch("/api/library", { cache: "no-store" });
      if (!libRes.ok) return;
      const libData = await libRes.json();
      if (Array.isArray(libData.items)) {
        encodeLibraryTsv(libData.items);
        render();
      }
    } catch {
      // ignore transient errors
    }
  }

  async function detectBridge() {
    if (window.location.protocol === "file:") return;
    try {
      const r = await fetch("/api/health", { cache: "no-store" });
      if (!r.ok) return;
      const data = await r.json();
      if (data && data.bridge) {
        bridge = data;
        await refreshLibrary();
      }
    } catch {
      // Static preview mode without host bridge
    }
  }

  function readSnap() {
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    let len = 0;
    if (typeof ex.b_tv_snapshot_with_lib === "function") {
      len = ex.b_tv_snapshot_with_lib(stPtr, STATE_U32S, vw, vh, libPtr, libByteLen, outPtr, OUT_BYTES) >>> 0;
    } else {
      len = ex.b_tv_snapshot_json(stPtr, STATE_U32S, vw, vh, outPtr, OUT_BYTES) >>> 0;
    }
    const u8 = new Uint8Array(ex.memory.buffer, outPtr, len);
    const json = new TextDecoder().decode(u8);
    try {
      return JSON.parse(json);
    } catch {
      throw new Error(`Invalid TV snapshot JSON (bytes=${len}/${OUT_BYTES})`);
    }
  }

  function resolveActionPayload(act, preSnap, postSnap) {
    const payload = {
      action: act,
      volume: postSnap.volume,
      muted: postSnap.muted,
      display_mode: postSnap.display_mode,
    };
    if (act === "PlayMedia" || act === "LaunchCommand") {
      let tile = null;
      if (preSnap.overlay === "Detail") {
        tile = preSnap.rails[preSnap.overlay_rail]?.tiles[preSnap.overlay_col] || null;
      } else if (preSnap.zone === "Hero") {
        tile = preSnap.rails[0]?.tiles[0] || null;
      }
      if (tile) {
        payload.title = tile.title;
        payload.command = tile.command;
        if (typeof tile.resume_sec === "number") {
          payload.resume_sec = tile.resume_sec;
        }
      }
    }
    return payload;
  }

  async function dispatchBridgeAction(payload) {
    if (!bridge || !bridge.token) return;
    try {
      const res = await fetch("/api/action", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Blood-TV-Token": bridge.token,
        },
        body: JSON.stringify(payload),
      });
      const data = await res.json();
      if (data && data.status) {
        showToast(data.status);
        render();
      }
      if (payload.action === "LaunchCommand" && String(payload.command || "").startsWith("scan:")) {
        await refreshLibrary();
      }
    } catch {
      showToast("Bridge action request failed");
      render();
    }
  }

  function handleActionCode(actCode, preSnap) {
    const act = ACTION[actCode];
    const postSnap = readSnap();
    if (act === "PlayMedia") showToast("Launching playback in mpv...");
    else if (act === "LaunchCommand") showToast("Launching target...");
    else if (act === "ApplyAudio") showToast(`Volume ${postSnap.muted ? "Muted" : `${postSnap.volume}%`}`);
    else if (act === "Sleep" || act === "Reboot" || act === "PowerOff") showToast(`Power action: ${act}`);
    render(true);
    if (act && bridge) {
      dispatchBridgeAction(resolveActionPayload(act, preSnap, postSnap));
    }
  }

  function sendNav(code) {
    const preSnap = readSnap();
    let actCode = 0;
    if (typeof ex.b_tv_nav_with_lib === "function") {
      actCode = ex.b_tv_nav_with_lib(stPtr, STATE_U32S, code, libPtr, libByteLen) >>> 0;
    } else {
      actCode = ex.b_tv_nav(stPtr, STATE_U32S, code) >>> 0;
    }
    handleActionCode(actCode, preSnap);
  }

  function activateTarget(kind, idxA, idxB) {
    if (typeof ex.b_tv_activate_target !== "function") return;
    const preSnap = readSnap();
    const actCode = ex.b_tv_activate_target(stPtr, STATE_U32S, kind, idxA, idxB, libPtr, libByteLen) >>> 0;
    handleActionCode(actCode, preSnap);
  }

  function scrollFocusedIntoView(snap) {
    if (snap.overlay !== "None") return;
    if (snap.zone === "TopBar" || snap.zone === "Hero") {
      scrollEl.scrollTo({ top: 0, behavior: "smooth" });
      return;
    }
    if (snap.zone === "Rails") {
      const targetRail = railsEl.querySelector(`.rail[data-rail-idx="${snap.rail_idx}"]`);
      if (!targetRail) return;
      const boxRect = scrollEl.getBoundingClientRect();
      const railRect = targetRail.getBoundingClientRect();
      const topPad = 14;
      const bottomPad = 24;
      if (railRect.top < boxRect.top + topPad) {
        const delta = railRect.top - (boxRect.top + topPad);
        scrollEl.scrollBy({ top: delta, behavior: "smooth" });
      } else if (railRect.bottom > boxRect.bottom - bottomPad) {
        const delta = railRect.bottom - (boxRect.bottom - bottomPad);
        scrollEl.scrollBy({ top: delta, behavior: "smooth" });
      }
    }
  }

  function render(shouldScroll = false) {
    const snap = readSnap();
    const m = snap.metrics;

    const topPadY = Math.max(12, Math.round(m.pad_y * 0.72));
    const topPadBottom = Math.max(8, Math.round(m.section_gap * 0.45));
    topbarEl.style.padding = `${topPadY}px ${m.pad_x}px ${topPadBottom}px ${m.pad_x}px`;
    scrollEl.style.padding = `16px ${m.pad_x}px 36px ${m.pad_x}px`;
    scrollEl.style.gap = `${m.section_gap}px`;
    railsEl.style.gap = `${m.section_gap}px`;
    footerEl.style.padding = `10px ${m.pad_x}px ${Math.max(12, Math.round(m.pad_y * 0.55))}px ${m.pad_x}px`;

    const topMeta = [
      { label: "Search", icon: ICONS.search },
      { label: "Settings", icon: ICONS.settings },
      { label: "Power", icon: ICONS.power },
    ];
    const volText = snap.muted ? "Muted" : `${snap.volume}%`;
    const activeToast = toast || (snap.status !== "Ready" ? snap.status : "");

    topbarEl.innerHTML = `
      <div class="brand">
        <div class="brand-mark">${ICONS.tv}</div>
        <div class="brand-logo">BLOOD TV</div>
        ${m.compact_topbar ? "" : `<span class="pill-meta" id="tv-clock">${esc(formatClock())}</span>`}
        ${m.compact_topbar ? "" : `<span class="pill-meta">Vol ${esc(volText)} · ${esc(formatDisplayShort(snap.display_mode))}</span>`}
        ${activeToast && !m.compact_topbar ? `<span class="pill-meta toast">${esc(activeToast)}</span>` : ""}
      </div>
      <div class="top-actions" style="gap:${m.compact_topbar ? 8 : 12}px">
        ${topMeta.map((item, idx) => {
          const focused = snap.zone === "TopBar" && snap.top_idx === idx;
          const pad = m.compact_topbar ? "7px 12px" : "8px 16px";
          return `<button type="button" class="top-btn ${focused ? "focused" : ""}" style="padding:${pad}" data-top="${idx}">${item.icon}<span>${item.label}</span></button>`;
        }).join("")}
      </div>
    `;

    const heroPad = m.size_class === "Compact" ? 20 : 30;
    const heroTile = snap.rails[0]?.tiles[0] || null;
    const heroTitle = heroTile?.title || "Orbital Horizon";
    const heroPct = (heroTile && heroTile.duration_sec > 0 && heroTile.resume_sec > 0)
      ? Math.max(4, Math.min(100, Math.round((heroTile.resume_sec / heroTile.duration_sec) * 100)))
      : 80;
    const heroRemMin = (heroTile && heroTile.duration_sec > heroTile.resume_sec)
      ? Math.max(1, Math.round((heroTile.duration_sec - heroTile.resume_sec) / 60))
      : 24;
    heroWrapEl.innerHTML = `
      <div class="hero ${snap.zone === "Hero" ? "focused" : ""}" style="min-height:${m.hero_h}px; padding:${heroPad}px;" data-hero="1">
        <div class="hero-content">
          <div class="hero-badge">FEATURED • RESUME WATCHING</div>
          <div class="hero-title">${esc(heroTitle)}</div>
          ${m.compact_topbar ? "" : `
            <div class="hero-meta-row">
              <span class="hero-chip">4K HDR10</span>
              <span class="hero-sub">${heroRemMin}m remaining</span>
            </div>
            <div class="hero-progress"><div class="hero-progress-fill" style="width:${heroPct}%"></div></div>
          `}
        </div>
        ${m.compact_topbar ? "" : `
          <div class="hero-aside">
            <div class="hero-cta">${ICONS.play}<span>Resume</span></div>
          </div>
        `}
      </div>
    `;

    const cardPad = m.size_class === "Compact" ? 12 : 16;
    railsEl.innerHTML = snap.rails.map((rail, ri) => {
      const activeRail = snap.zone === "Rails" && snap.rail_idx === ri;
      const rangeLbl = rail.win_end === 0 ? "0/0" : `${rail.win_start + 1}–${rail.win_end} of ${rail.total}`;
      const visible = rail.tiles.slice(rail.win_start, rail.win_end);
      const hasMore = rail.total > m.visible_cols;
      return `
        <div class="rail ${activeRail ? "active" : ""}" data-rail-idx="${ri}">
          <div class="rail-head">
            <div class="rail-title-wrap">
              <div class="rail-title">${esc(rail.title)}</div>
            </div>
            <div class="rail-nav-right">
              ${hasMore ? `<button type="button" class="rail-arrow" data-rail-page="${ri}" data-dir="left" aria-label="Scroll left">‹</button>` : ""}
              <span class="rail-count">${rangeLbl}</span>
              ${hasMore ? `<button type="button" class="rail-arrow" data-rail-page="${ri}" data-dir="right" aria-label="Scroll right">›</button>` : ""}
            </div>
          </div>
          <div class="rail-row" style="gap:${m.rail_gap}px">
            ${visible.map((t, offset) => {
              const ci = rail.win_start + offset;
              const borderCol = t.focused ? "#f8fafc" : rgbaHex(t.accent_rgb, 0.55);
              const borderW = t.focused ? 2.5 : 1.5;
              const glowBg = `radial-gradient(circle at 88% 12%, ${rgbaHex(t.accent_rgb, t.focused ? 0.28 : 0.16)}, transparent 60%)`;
              const pct = (t.duration_sec > 0 && t.resume_sec > 0)
                ? Math.max(4, Math.min(100, Math.round((t.resume_sec / t.duration_sec) * 100)))
                : 0;
              return `
                <div class="card ${t.focused ? "focused" : ""}"
                     style="width:${m.card_w}px; height:${m.card_h}px; padding:${cardPad}px; border:${borderW}px solid ${borderCol}; background-image:${glowBg};"
                     data-rail="${ri}" data-col="${ci}">
                  <div class="card-top">
                    <div class="card-icon" style="color:${rgbHex(t.accent_rgb)}">${tileIcon(t)}</div>
                    <div class="card-badge">${esc(t.badge)}</div>
                  </div>
                  <div class="card-body">
                    <div class="card-title">${esc(t.title)}</div>
                    ${m.compact_topbar ? "" : `<div class="card-sub">${esc(t.subtitle)}</div>`}
                  </div>
                  ${pct > 0 ? `<div class="card-progress"><div class="card-progress-fill" style="width:${pct}%; background:${rgbHex(t.accent_rgb)}"></div></div>` : ""}
                </div>
              `;
            }).join("")}
          </div>
        </div>
      `;
    }).join("");

    footerEl.innerHTML = `
      <div class="footer-keys">
        <span class="kbd-hint"><kbd>↑↓←→</kbd> Navigate</span>
        <span class="kbd-hint"><kbd>Enter</kbd> Select</span>
        <span class="kbd-hint"><kbd>Esc</kbd> Back</span>
        <span class="kbd-hint"><kbd>H</kbd> Home</span>
        <span class="kbd-hint"><kbd>F11</kbd> Fullscreen</span>
      </div>
      <div>Blood TV OS · Wasm</div>
    `;

    let overlayHtml = "";
    const modalPad = m.size_class === "Compact" ? 20 : 28;
    if (snap.overlay === "Detail") {
      const tile = snap.rails[snap.overlay_rail]?.tiles[snap.overlay_col];
      if (tile) {
        const primaryLabel = tile.kind === "Media" ? "▶ Play in mpv" : "Launch";
        overlayHtml = `
          <div class="modal-backdrop" data-backdrop="1">
            <div class="modal" style="width:${m.modal_w}px; padding:${modalPad}px;">
              <div class="modal-title">${esc(tile.title)}</div>
              <div class="modal-sub">${esc(tile.subtitle)}</div>
              <div class="modal-code">Target: ${esc(tile.command)}</div>
              <div class="modal-actions">
                <button type="button" class="modal-btn primary" data-detail-act="1">${primaryLabel}</button>
                <button type="button" class="modal-btn" data-detail-act="0">Back</button>
              </div>
            </div>
          </div>
        `;
      }
    } else if (snap.overlay === "Settings") {
      const rows = [
        "Wi-Fi: HomeNet-5G",
        "Bluetooth: Living Room Remote",
        `Volume (←/→, Enter=Mute): ${volText}`,
        `Display (Enter=Toggle): ${snap.display_mode}`,
      ];
      overlayHtml = `
        <div class="modal-backdrop" data-backdrop="1">
          <div class="modal" style="width:${m.modal_w}px; padding:${modalPad}px;">
            <div class="modal-title">System Settings</div>
            ${rows.map((r, i) => `<div class="modal-row ${snap.settings_idx === i ? "selected" : ""}" data-modal-row="${i}">${esc(r)}</div>`).join("")}
            <div class="modal-sub">↑/↓ Select &nbsp;•&nbsp; ←/→ Adjust &nbsp;•&nbsp; Esc Back</div>
          </div>
        </div>
      `;
    } else if (snap.overlay === "PowerMenu") {
      const opts = ["Sleep TV", "Reboot", "Power Off"];
      const pw = Math.min(380, m.modal_w);
      overlayHtml = `
        <div class="modal-backdrop" data-backdrop="1">
          <div class="modal power" style="width:${pw}px; padding:${modalPad}px;">
            <div class="modal-title">Power</div>
            ${opts.map((o, i) => `<div class="modal-row ${snap.power_idx === i ? "selected" : ""}" data-modal-row="${i}">${esc(o)}</div>`).join("")}
            <div class="modal-sub">↑/↓ Choose &nbsp;•&nbsp; Enter Confirm &nbsp;•&nbsp; Esc Cancel</div>
          </div>
        </div>
      `;
    }
    overlayEl.innerHTML = overlayHtml;

    if (shouldScroll) {
      requestAnimationFrame(() => scrollFocusedIntoView(snap));
    }
  }

  root.addEventListener("click", (e) => {
    const target = e.target;
    if (!(target instanceof Element)) return;
    const clickedBtn = target.closest("button");
    if (clickedBtn instanceof HTMLElement) clickedBtn.blur();

    const topBtn = target.closest("[data-top]");
    if (topBtn) {
      activateTarget(TARGET.TopBar, Number(topBtn.getAttribute("data-top")), 0);
      return;
    }

    const heroEl = target.closest("[data-hero]");
    if (heroEl) {
      activateTarget(TARGET.Hero, 0, 0);
      return;
    }

    const pageBtn = target.closest("[data-rail-page]");
    if (pageBtn) {
      const ri = Number(pageBtn.getAttribute("data-rail-page"));
      const dirFlag = pageBtn.getAttribute("data-dir") === "left" ? 0 : 1;
      activateTarget(4, ri, dirFlag);
      return;
    }

    const cardEl = target.closest("[data-rail][data-col]");
    if (cardEl) {
      activateTarget(TARGET.Tile, Number(cardEl.getAttribute("data-rail")), Number(cardEl.getAttribute("data-col")));
      return;
    }

    const detailBtn = target.closest("[data-detail-act]");
    if (detailBtn) {
      activateTarget(TARGET.Modal, Number(detailBtn.getAttribute("data-detail-act")), 0);
      return;
    }

    const modalRow = target.closest("[data-modal-row]");
    if (modalRow) {
      activateTarget(TARGET.Modal, Number(modalRow.getAttribute("data-modal-row")), 0);
      return;
    }

    if (target.matches("[data-backdrop]")) {
      sendNav(DIR.Back);
    }
  });

  window.addEventListener("keydown", (e) => {
    if (e.key === "ArrowUp") { e.preventDefault(); sendNav(DIR.Up); }
    else if (e.key === "ArrowDown") { e.preventDefault(); sendNav(DIR.Down); }
    else if (e.key === "ArrowLeft") { e.preventDefault(); sendNav(DIR.Left); }
    else if (e.key === "ArrowRight") { e.preventDefault(); sendNav(DIR.Right); }
    else if (e.key === "Enter" || e.key === " ") { e.preventDefault(); sendNav(DIR.Select); }
    else if (e.key === "Escape" || e.key === "Backspace") { e.preventDefault(); sendNav(DIR.Back); }
    else if (e.key === "Home" || e.key === "h" || e.key === "H") { e.preventDefault(); sendNav(DIR.Home); }
    else if (e.key === "F11") {
      e.preventDefault();
      if (!document.fullscreenElement) {
        document.documentElement.requestFullscreen?.().catch(() => {});
      } else {
        document.exitFullscreen?.().catch(() => {});
      }
    }
  });

  window.addEventListener("resize", () => render(false));
  setInterval(() => {
    const clockEl = document.getElementById("tv-clock");
    if (clockEl) clockEl.textContent = formatClock();
  }, 30000);
  render(true);
  detectBridge();
}

boot();
