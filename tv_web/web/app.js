const DIR = {
  Up: 0,
  Down: 1,
  Left: 2,
  Right: 3,
  Select: 4,
  Back: 5,
  Home: 6,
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

function rgbHex(u) {
  return "#" + (u >>> 0).toString(16).padStart(6, "0");
}

function esc(s) {
  return String(s)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
}

async function boot() {
  const res = await fetch("./tv_core.wasm");
  const bytes = await res.arrayBuffer();
  const { instance } = await WebAssembly.instantiate(bytes, {});
  const ex = instance.exports;
  if (typeof ex.__wasm_call_ctors === "function") ex.__wasm_call_ctors();

  const STATE_U32S = 24;
  const OUT_BYTES = 16384;
  const stPtr = ex.blood_alloc(STATE_U32S * 4, 16) >>> 0;
  const outPtr = ex.blood_alloc(OUT_BYTES, 16) >>> 0;

  ex.b_tv_init(stPtr, STATE_U32S);

  let toast = "";
  let bridge = null;

  async function detectBridge() {
    if (window.location.protocol === "file:") return;
    try {
      const r = await fetch("/api/health", { cache: "no-store" });
      if (!r.ok) return;
      const data = await r.json();
      if (data && data.bridge) {
        bridge = data;
        const libRes = await fetch("/api/library", { cache: "no-store" });
        if (libRes.ok) {
          const libData = await libRes.json();
          const count = Array.isArray(libData.items) ? libData.items.length : 0;
          if (count > 0) {
            toast = `Host bridge active (${count} local media item${count === 1 ? "" : "s"})`;
          } else {
            toast = data.live ? "Host bridge active (live)" : "Host bridge active (dry-run)";
          }
        }
        render();
      }
    } catch {
      // Static preview mode without host bridge
    }
  }

  function readSnap() {
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const len = ex.b_tv_snapshot_json(stPtr, STATE_U32S, vw, vh, outPtr, OUT_BYTES) >>> 0;
    const u8 = new Uint8Array(ex.memory.buffer, outPtr, len);
    const json = new TextDecoder().decode(u8);
    return JSON.parse(json);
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
        toast = data.status;
        render();
      }
    } catch {
      toast = "Bridge action request failed";
      render();
    }
  }

  function sendNav(code) {
    const preSnap = readSnap();
    const actCode = ex.b_tv_nav(stPtr, STATE_U32S, code) >>> 0;
    const act = ACTION[actCode];
    const postSnap = readSnap();
    if (act === "PlayMedia") toast = "Simulated mpv launch (--fullscreen --hwdec=auto-safe)";
    else if (act === "LaunchCommand") toast = "Simulated app/source launch";
    else if (act === "ApplyAudio") toast = "Audio updated via wpctl";
    else if (act === "Sleep" || act === "Reboot" || act === "PowerOff") toast = `Power action: ${act}`;
    render();
    if (act && bridge) {
      dispatchBridgeAction(resolveActionPayload(act, preSnap, postSnap));
    }
  }

  function render() {
    const snap = readSnap();
    const m = snap.metrics;
    const root = document.getElementById("app");
    root.style.padding = `${m.pad_y}px ${m.pad_x}px`;
    root.style.gap = `${m.section_gap}px`;

    const topLabels = ["Search", "Settings", "Power"];
    const volText = snap.muted ? "Muted" : `${snap.volume}%`;
    const statusText = toast || snap.status;

    const topHtml = `
      <div class="topbar">
        <div class="brand">
          <div class="brand-logo">BLOOD TV</div>
          ${m.compact_topbar ? "" : `<span class="pill-meta">${esc(statusText)}</span>`}
          ${m.compact_topbar ? "" : `<span class="pill-meta">${esc(m.size_class)} · ${Math.round(window.innerWidth)}×${Math.round(window.innerHeight)} · ${m.visible_cols} cols</span>`}
          ${m.compact_topbar ? "" : `<span class="pill-meta">Vol ${esc(volText)} · ${esc(snap.display_mode)}</span>`}
        </div>
        <div class="top-actions" style="gap:${m.compact_topbar ? 8 : 14}px">
          ${topLabels.map((lbl, idx) => {
            const focused = snap.zone === "TopBar" && snap.top_idx === idx;
            const pad = m.compact_topbar ? "8px 12px" : "10px 18px";
            return `<button class="top-btn ${focused ? "focused" : ""}" style="padding:${pad}" data-top="${idx}">${lbl}</button>`;
          }).join("")}
        </div>
      </div>
    `;

    const heroPad = m.size_class === "Compact" ? 18 : 28;
    const heroHtml = `
      <div class="hero ${snap.zone === "Hero" ? "focused" : ""}" style="height:${m.hero_h}px; padding:${heroPad}px; gap:8px;" data-hero="1">
        <div class="hero-badge">FEATURED • RESUME WATCHING</div>
        <div class="hero-title">Orbital Horizon</div>
        ${m.compact_topbar ? "" : `<div class="hero-sub">4K HDR10 • 24m remaining • Press Enter to Resume</div>`}
      </div>
    `;

    const cardPad = m.size_class === "Compact" ? 12 : 16;
    const railsHtml = snap.rails.map((rail, ri) => {
      const rangeLbl = rail.win_end === 0 ? "0/0" : `${rail.win_start + 1}..${rail.win_end}/${rail.total}`;
      const visible = rail.tiles.slice(rail.win_start, rail.win_end);
      return `
        <div class="rail">
          <div class="rail-head">
            <div class="rail-title">${esc(rail.title)}</div>
            <div class="rail-count">${rangeLbl}</div>
          </div>
          <div class="rail-row" style="gap:${m.rail_gap}px">
            ${visible.map((t, offset) => {
              const ci = rail.win_start + offset;
              const borderCol = t.focused ? "#fafcff" : rgbHex(t.accent_rgb);
              const borderW = t.focused ? 3 : 1.5;
              return `
                <div class="card ${t.focused ? "focused" : ""}"
                     style="width:${m.card_w}px; height:${m.card_h}px; padding:${cardPad}px; border:${borderW}px solid ${borderCol};"
                     data-rail="${ri}" data-col="${ci}">
                  <div class="card-badge">${esc(t.badge)}</div>
                  <div class="card-title">${esc(t.title)}</div>
                  ${m.compact_topbar ? "" : `<div class="card-sub">${esc(t.subtitle)}</div>`}
                </div>
              `;
            }).join("")}
          </div>
        </div>
      `;
    }).join("");

    let overlayHtml = "";
    const modalPad = m.size_class === "Compact" ? 20 : 28;
    if (snap.overlay === "Detail") {
      const tile = snap.rails[snap.overlay_rail]?.tiles[snap.overlay_col];
      if (tile) {
        overlayHtml = `
          <div class="modal-backdrop">
            <div class="modal" style="width:${m.modal_w}px; padding:${modalPad}px;">
              <div class="modal-title">${esc(tile.title)}</div>
              <div class="modal-sub">${esc(tile.subtitle)}</div>
              <div class="modal-code">Target: ${esc(tile.command)}</div>
              <div class="modal-sub">Enter: Play / Launch &nbsp;•&nbsp; Esc: Back</div>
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
        <div class="modal-backdrop">
          <div class="modal" style="width:${m.modal_w}px; padding:${modalPad}px;">
            <div class="modal-title">System Settings</div>
            ${rows.map((r, i) => `<div class="modal-row ${snap.settings_idx === i ? "selected" : ""}">${esc(r)}</div>`).join("")}
            <div class="modal-sub">↑/↓ Select &nbsp;•&nbsp; ←/→ Adjust &nbsp;•&nbsp; Esc Back</div>
          </div>
        </div>
      `;
    } else if (snap.overlay === "PowerMenu") {
      const opts = ["Sleep TV", "Reboot", "Power Off"];
      const pw = Math.min(380, m.modal_w);
      overlayHtml = `
        <div class="modal-backdrop">
          <div class="modal power" style="width:${pw}px; padding:${modalPad}px;">
            <div class="modal-title">Power</div>
            ${opts.map((o, i) => `<div class="modal-row ${snap.power_idx === i ? "selected" : ""}">${esc(o)}</div>`).join("")}
            <div class="modal-sub">↑/↓ Choose &nbsp;•&nbsp; Enter Confirm &nbsp;•&nbsp; Esc Cancel</div>
          </div>
        </div>
      `;
    }

    root.innerHTML = `
      ${topHtml}
      <div class="body-scroll" style="gap:${m.section_gap}px">
        ${heroHtml}
        <div class="rails" style="gap:${m.section_gap}px">${railsHtml}</div>
      </div>
      ${overlayHtml}
    `;
  }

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

  window.addEventListener("resize", render);
  render();
  detectBridge();
}

boot();
