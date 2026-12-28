// WolfWeb Entertainment Mode floating TV bar — injected ONLY on tabs launched from Entertainment Mode.
// Uses a closed shadow root so streaming sites cannot restyle or read it. Auto-hides shortly after load and reveals
// whenever the pointer touches the top edge of the screen (or Alt+Shift+E is pressed).
(() => {
  if (window.top !== window || document.contentType !== "text/html") return;

  const REVEAL_ZONE_PX = 6;
  const INITIAL_SHOW_MS = 3200;
  const HIDE_DELAY_MS = 900;

  let host = null;
  let bar = null;
  let fsBtn = null;
  let fsLabel = null;
  let errEl = null;
  let hideTimer = null;
  let pointerInside = false;
  let focusInside = false;
  let active = false;

  function scheduleHide(delay = HIDE_DELAY_MS) {
    clearTimeout(hideTimer);
    if (pointerInside || focusInside) return;
    hideTimer = setTimeout(() => {
      if (bar && !pointerInside && !focusInside) bar.classList.remove("is-visible");
    }, delay);
  }

  function reveal(autoHideMs = 0) {
    if (!bar) return;
    bar.classList.add("is-visible");
    clearTimeout(hideTimer);
    if (autoHideMs > 0) scheduleHide(autoHideMs);
  }

  function updateFullscreenLabel(on) {
    if (!fsBtn || !fsLabel) return;
    fsBtn.setAttribute("aria-pressed", String(!!on));
    fsLabel.textContent = on ? "Windowed" : "Full screen";
  }

  function showError(msg) {
    if (!errEl) return;
    errEl.textContent = msg;
    errEl.hidden = !msg;
    if (msg) reveal(0);
  }

  function mount(fullscreen) {
    if (host) return;
    host = document.createElement("wolfweb-tv-bar");
    const root = host.attachShadow({ mode: "closed" });
    root.innerHTML = `
      <style>
        :host {
          all: initial;
          position: fixed;
          top: 0;
          left: 50%;
          transform: translateX(-50%);
          z-index: 2147483647;
          pointer-events: none;
        }
        .pill {
          display: inline-flex;
          align-items: center;
          gap: 6px;
          margin-top: 10px;
          padding: 6px 8px;
          border-radius: 999px;
          background: rgba(11, 12, 18, 0.94);
          border: 1px solid rgba(255, 255, 255, 0.24);
          box-shadow: 0 12px 30px rgba(0, 0, 0, 0.55);
          backdrop-filter: blur(12px);
          font: 600 13px/1 system-ui, -apple-system, "Segoe UI", sans-serif;
          color: #f5f6fa;
          pointer-events: auto;
          transform: translateY(-140%);
          opacity: 0;
          transition: transform 180ms cubic-bezier(0.2, 0.8, 0.2, 1), opacity 180ms ease;
        }
        .pill.is-visible {
          transform: translateY(0);
          opacity: 1;
        }
        button {
          all: unset;
          display: inline-flex;
          align-items: center;
          gap: 6px;
          min-height: 36px;
          padding: 0 14px;
          border-radius: 999px;
          cursor: pointer;
          color: #f5f6fa;
          background: rgba(255, 255, 255, 0.1);
          border: 1px solid transparent;
          white-space: nowrap;
        }
        button:hover {
          background: rgba(255, 255, 255, 0.22);
        }
        button:focus-visible {
          outline: 2px solid #ffffff;
          outline-offset: 2px;
          box-shadow: 0 0 0 4px rgba(196, 30, 30, 0.7);
        }
        .btn-hub {
          background: #c41e1e;
          color: #fff;
        }
        .btn-hub:hover {
          background: #df2b2b;
        }
        .btn-exit:hover {
          background: rgba(196, 30, 30, 0.85);
        }
        .btn-hide {
          min-width: 36px;
          padding: 0;
          justify-content: center;
          background: transparent;
          color: #cbd5e1;
          font-size: 16px;
        }
        .err {
          margin-top: 6px;
          padding: 6px 12px;
          border-radius: 10px;
          background: #3d1215;
          color: #fecaca;
          border: 1px solid rgba(248, 113, 113, 0.55);
          font: 500 12px/1.4 system-ui, -apple-system, sans-serif;
          text-align: center;
          pointer-events: auto;
        }
        .err[hidden] { display: none; }
        @media (prefers-reduced-motion: reduce) {
          .pill { transition: none; }
        }
        @media print { :host { display: none; } }
      </style>
      <div class="pill" role="toolbar" aria-label="WolfWeb Entertainment controls">
        <button type="button" class="btn-hub" data-act="hub">Channels</button>
        <button type="button" data-act="toggle-fullscreen" aria-pressed="false">
          <span data-part="fs-label">Full screen</span>
        </button>
        <button type="button" class="btn-exit" data-act="exit">✕ Exit TV mode</button>
        <button type="button" class="btn-hide" data-act="dismiss" aria-label="Hide TV bar" title="Hide (touch top edge or Alt+Shift+E to show)">×</button>
      </div>
      <div class="err" role="alert" aria-live="assertive" hidden></div>
    `;

    bar = root.querySelector(".pill");
    fsBtn = root.querySelector('[data-act="toggle-fullscreen"]');
    fsLabel = root.querySelector('[data-part="fs-label"]');
    errEl = root.querySelector(".err");
    updateFullscreenLabel(fullscreen);

    bar.addEventListener("mouseenter", () => {
      pointerInside = true;
      clearTimeout(hideTimer);
    });
    bar.addEventListener("mouseleave", () => {
      pointerInside = false;
      scheduleHide();
    });
    bar.addEventListener("focusin", () => {
      focusInside = true;
      clearTimeout(hideTimer);
    });
    bar.addEventListener("focusout", () => {
      focusInside = false;
      scheduleHide();
    });

    root.addEventListener("click", async (e) => {
      const btn = e.target.closest("[data-act]");
      if (!btn) return;
      const act = btn.dataset.act;
      if (act === "dismiss") {
        pointerInside = false;
        focusInside = false;
        clearTimeout(hideTimer);
        bar.classList.remove("is-visible");
        showError("");
        return;
      }
      try {
        showError("");
        const res = await chrome.runtime.sendMessage({ tvBar: act });
        if (!res || res.ok === false) {
          throw new Error((res && res.error) || "WolfWeb refused that command.");
        }
        if (act === "toggle-fullscreen") updateFullscreenLabel(res.fullscreen);
      } catch (err) {
        showError((err && err.message) || "Couldn't reach WolfWeb.");
      }
    });

    (document.documentElement || document.body).appendChild(host);
    reveal(INITIAL_SHOW_MS);

    document.addEventListener("mousemove", (e) => {
      if (e.clientY <= REVEAL_ZONE_PX) {
        reveal(0);
      } else if (bar.classList.contains("is-visible") && !pointerInside && !focusInside && e.clientY > 88) {
        scheduleHide(HIDE_DELAY_MS);
      }
    }, { passive: true });

    document.addEventListener("keydown", (e) => {
      if (e.altKey && e.shiftKey && (e.key === "e" || e.key === "E")) {
        e.preventDefault();
        if (bar.classList.contains("is-visible")) {
          pointerInside = false;
          focusInside = false;
          bar.classList.remove("is-visible");
        } else {
          reveal(0);
          const hub = root.querySelector(".btn-hub");
          if (hub) hub.focus();
        }
      }
    });
  }

  chrome.runtime.sendMessage({ tvBar: "status" })
    .then((res) => {
      if (res && res.ok && res.active) {
        active = true;
        mount(!!res.fullscreen);
      }
    })
    .catch(() => {});

  // Keep label synced if background reports fullscreen changes.
  chrome.runtime.onMessage.addListener((msg) => {
    if (active && msg && typeof msg.tvFullscreenChanged === "boolean") {
      updateFullscreenLabel(msg.tvFullscreenChanged);
    }
  });
})();
