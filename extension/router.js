// WolfWeb clean-URL router: when loaded as chrome://newtab/?wolfweb=<page>, Chromium keeps the URL bar blank
// (no chrome-extension://... address and no plugin chip) because entry->GetVirtualURL() stays on chrome://newtab/.
// Calling history.replaceState to /<page> updates entry->GetURL() so the NTP footer stays hidden (wolfweb-ntp-footer
// patch), then this script swaps in the target built-in page and executes its scripts in exact order.
(() => {
  const ALLOWED = new Set([
    "entertainment.html",
    "daily.html",
    "settings.html",
    "import.html",
    "chains.html",
  ]);

  function parseTarget(search, fallbackHash) {
    const raw = new URLSearchParams(search || "").get("wolfweb");
    if (!raw) return null;
    // Split optional fragment and query cleanly.
    const hashIdx = raw.indexOf("#");
    const hash = hashIdx !== -1 ? raw.slice(hashIdx) : (fallbackHash || "");
    const beforeHash = hashIdx !== -1 ? raw.slice(0, hashIdx) : raw;
    const queryIdx = beforeHash.indexOf("?");
    const query = queryIdx !== -1 ? beforeHash.slice(queryIdx) : "";
    const file = (queryIdx !== -1 ? beforeHash.slice(0, queryIdx) : beforeHash).replace(/^\/+/, "");
    if (!ALLOWED.has(file)) return null;
    return { file, query, hash, relative: `/${file}${query}${hash}` };
  }

  // Export for unit tests in non-browser contexts.
  if (typeof window !== "undefined") {
    window.__WOLFWEB_ROUTER__ = { parseTarget, ALLOWED };
  }

  const target = parseTarget(location.search, location.hash);
  if (!target) return;

  window.__WOLFWEB_ROUTED__ = true;
  document.documentElement.hidden = true;

  // Keep entry->GetVirtualURL() on chrome://newtab/... while updating entry->GetURL() to /<page>.
  try {
    history.replaceState(null, "", target.relative);
  } catch {
    // Continue even if replaceState fails.
  }

  const domReady = () =>
    document.readyState === "loading"
      ? new Promise((resolve) => document.addEventListener("DOMContentLoaded", resolve, { once: true }))
      : Promise.resolve();

  function loadScriptSequential(src) {
    return new Promise((resolve) => {
      const s = document.createElement("script");
      s.src = chrome.runtime.getURL(src);
      s.async = false;
      s.addEventListener("load", () => resolve(true), { once: true });
      s.addEventListener("error", () => resolve(false), { once: true });
      document.body.appendChild(s);
    });
  }

  async function mount() {
    try {
      const res = await fetch(chrome.runtime.getURL(target.file), { cache: "no-store" });
      if (!res.ok) throw new Error(`Couldn't load ${target.file} (${res.status}).`);
      const html = await res.text();
      const parsed = new DOMParser().parseFromString(html, "text/html");
      await domReady();

      document.title = parsed.title || "WolfWeb";

      // Update favicon and swap page-specific stylesheets while preserving theme.css.
      const icon = parsed.head.querySelector('link[rel="icon"]');
      if (icon) {
        let existingIcon = document.head.querySelector('link[rel="icon"]');
        if (!existingIcon) {
          existingIcon = document.createElement("link");
          existingIcon.rel = "icon";
          document.head.appendChild(existingIcon);
        }
        existingIcon.href = icon.getAttribute("href") || existingIcon.href;
      }

      document.head.querySelectorAll('link[rel="stylesheet"]').forEach((link) => {
        const href = link.getAttribute("href") || "";
        if (href !== "theme.css") link.remove();
      });
      const newCssLoads = [];
      for (const link of parsed.head.querySelectorAll('link[rel="stylesheet"]')) {
        const href = link.getAttribute("href") || "";
        if (!href || href === "theme.css") continue;
        const copy = document.createElement("link");
        copy.rel = "stylesheet";
        copy.href = href;
        newCssLoads.push(
          new Promise((resolve) => {
            copy.addEventListener("load", resolve, { once: true });
            copy.addEventListener("error", resolve, { once: true });
          }),
        );
        document.head.appendChild(copy);
      }

      // Copy body attributes (class, etc.) and nodes, stripping script tags so we execute them sequentially below.
      const scripts = [...parsed.body.querySelectorAll("script[src]")].map((s) => s.getAttribute("src")).filter(Boolean);
      parsed.body.querySelectorAll("script").forEach((s) => s.remove());

      document.body.className = parsed.body.className;
      document.body.replaceChildren(...[...parsed.body.childNodes].map((n) => document.importNode(n, true)));

      if (newCssLoads.length) {
        await Promise.race([Promise.all(newCssLoads), new Promise((r) => setTimeout(r, 400))]);
      }
      document.documentElement.hidden = false;

      for (const src of scripts) {
        await loadScriptSequential(src);
      }
    } catch (e) {
      await domReady();
      document.documentElement.hidden = false;
      const box = document.createElement("p");
      box.setAttribute("role", "alert");
      box.className = "msg msg-err";
      box.style.margin = "24px";
      box.textContent = `WolfWeb couldn't open this page: ${(e && e.message) || e}`;
      document.body.replaceChildren(box);
    }
  }

  mount();
})();
