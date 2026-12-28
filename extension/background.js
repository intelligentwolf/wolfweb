// WolfWeb extension service worker.
/* global WOLFWEB_FEATURES, WOLFWEB_MENUBAR, WOLFWEB_PINNED */
importScripts("features.js", "engine.js", "menubar.js", "pinned.js");

// Pinned tabs come back at every start (pinned.js). Listeners first: a service worker's must be added at once.
WOLFWEB_PINNED.listen();
WOLFWEB_PINNED.restore().catch((e) => console.error("WolfWeb pinned tabs:", e));

// Menu bar on the bookmarks bar (for engines without the built-in menu bar), kept in step with WolfWeb settings.
const syncMenuBar = () => WOLFWEB_MENUBAR.sync().catch((e) => console.error("WolfWeb menu bar:", e));
chrome.runtime.onStartup.addListener(syncMenuBar);
chrome.runtime.onInstalled.addListener(syncMenuBar);
// Also whenever the worker starts: for an extension loaded from the command line Chromium doesn't reliably send
// onStartup/onInstalled to an existing profile (observed — the menus never appeared). sync() is cheap when the
// menus are already right.
syncMenuBar();
chrome.storage.onChanged.addListener((changes, area) => {
  if (area === "local" && (changes.features || changes.engine)) syncMenuBar();
});

// First run: offer to bring bookmarks, history, passwords and extensions over from other browsers.
// WolfWeb loads this extension with --load-extension, which Chromium reports as a fresh "install" at every start
// (observed), so a stored flag — not the install reason alone — decides whether this is really the first run.
chrome.runtime.onInstalled.addListener(async (details) => {
  if (details.reason !== "install") return;
  const { welcomed } = await chrome.storage.local.get({ welcomed: false });
  if (welcomed) return;
  await chrome.storage.local.set({ welcomed: true });
  await chrome.tabs.create({ url: chrome.runtime.getURL("import.html#welcome") });
});

// The toolbar button opens quick commands (its popup); the notes panel opens from there or the side-panel menu.
chrome.sidePanel.setPanelBehavior({ openPanelOnActionClick: false }).catch(() => {});

// The import page (import.html) brings another browser's pinned tabs in; they're pinned and kept here (pinned.js).
// Only that page may ask: content scripts in web pages share this extension's id, so the sender's address decides.
chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!msg || !Array.isArray(msg.pinnedAdopt)) return;
  if (sender.id !== chrome.runtime.id || !(sender.url || "").startsWith(chrome.runtime.getURL("import.html"))) return;
  WOLFWEB_PINNED.adopt(msg.pinnedAdopt).then(
    (result) => reply({ ok: true, ...result }),
    (e) => reply({ ok: false, error: String((e && e.message) || e) }),
  );
  return true; // answer asynchronously
});

// Mouse gestures (gestures.js) and the status bar (statusbar.js) ask for what a page can't do itself.
chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!msg || !sender.tab) return;
  const tabId = sender.tab.id;
  if (msg.gesture === "close-tab") chrome.tabs.remove(tabId);
  else if (msg.gesture === "new-tab") chrome.tabs.create({ windowId: sender.tab.windowId, index: sender.tab.index + 1 });
  else if (msg.statusBar === "zoom-get") {
    chrome.tabs.getZoom(tabId).then((zoom) => reply({ zoom }), () => reply({}));
    return true; // answer asynchronously
  } else if (msg.statusBar === "zoom-in" || msg.statusBar === "zoom-out" || msg.statusBar === "zoom-reset") {
    chrome.tabs.getZoom(tabId).then((z) => {
      const next = msg.statusBar === "zoom-reset" ? 0 : Math.min(5, Math.max(0.25, z + (msg.statusBar === "zoom-in" ? 0.1 : -0.1)));
      return chrome.tabs.setZoom(tabId, next);
    });
  } else if (msg.statusBar === "settings") {
    chrome.tabs.create({ url: chrome.runtime.getURL("settings.html"), index: sender.tab.index + 1 });
  } else if (msg.statusBar === "wolfnews" || msg.statusBar === "wolfweb-tv") {
    const url = chrome.runtime.getURL(msg.statusBar === "wolfnews" ? "daily.html" : "entertainment.html");
    if (sender.tab.pinned) {
      chrome.tabs.create({ url, index: sender.tab.index + 1 });
    } else {
      chrome.tabs.update(tabId, { url });
    }
  }
});

// Tell a page's status bar when its zoom changes (from any source: keyboard, menu, status bar).
chrome.tabs.onZoomChange.addListener(({ tabId, newZoomFactor }) => {
  chrome.tabs.sendMessage(tabId, { zoomChanged: newZoomFactor }).catch(() => {});
});

// ── Entertainment Mode (Firestick-style launcher & in-channel TV bar) ─────────────────────────────────────────────
const TV_HUB_URL = "chrome://newtab/?wolfweb=entertainment.html";
const TV_HUB_EXT_URL = chrome.runtime.getURL("entertainment.html");
const NEWTAB_URL = chrome.runtime.getURL("newtab.html");
let tvQueue = Promise.resolve();
const tvSerial = (job) => (tvQueue = tvQueue.then(job, job));

async function getTvState() {
  const [{ tvTabs, tvPrevWindowState }, local] = await Promise.all([
    chrome.storage.session.get({ tvTabs: {}, tvPrevWindowState: {} }),
    chrome.storage.local.get({ tvActiveTabs: {}, tvPrevWindowState: {} }),
  ]);
  return {
    tvTabs: { ...(local.tvActiveTabs || {}), ...(tvTabs || {}) },
    tvPrevWindowState: { ...(local.tvPrevWindowState || {}), ...(tvPrevWindowState || {}) },
  };
}

async function setTvTab(tabId, active) {
  const [sess, local] = await Promise.all([
    chrome.storage.session.get({ tvTabs: {} }),
    chrome.storage.local.get({ tvActiveTabs: {} }),
  ]);
  const sTabs = sess.tvTabs || {};
  const lTabs = local.tvActiveTabs || {};
  if (active) {
    sTabs[tabId] = true;
    lTabs[tabId] = Date.now();
  } else {
    delete sTabs[tabId];
    delete lTabs[tabId];
  }
  await Promise.all([
    chrome.storage.session.set({ tvTabs: sTabs }),
    chrome.storage.local.set({ tvActiveTabs: lTabs }),
  ]);
}

async function notifyTvFullscreen(windowId, fullscreen) {
  const { tvTabs } = await getTvState();
  const ids = Object.keys(tvTabs).map(Number).filter(Number.isFinite);
  if (!ids.length) return;
  const tabs = await chrome.tabs.query({ windowId }).catch(() => []);
  for (const t of tabs) {
    if (tvTabs[t.id]) {
      chrome.tabs.sendMessage(t.id, { tvFullscreenChanged: fullscreen }).catch(() => {});
    }
  }
}

async function setWindowFullscreen(windowId, wantFullscreen) {
  const win = await chrome.windows.get(windowId);
  const state = await getTvState();
  let updated = win;
  if (wantFullscreen) {
    if (win.state !== "fullscreen") {
      state.tvPrevWindowState[windowId] = win.state === "maximized" ? "maximized" : "normal";
      await Promise.all([
        chrome.storage.session.set({ tvPrevWindowState: state.tvPrevWindowState }),
        chrome.storage.local.set({ tvPrevWindowState: state.tvPrevWindowState }),
      ]);
      updated = await chrome.windows.update(windowId, { state: "fullscreen" });
    }
  } else {
    const restore = state.tvPrevWindowState[windowId] || "normal";
    if (windowId in state.tvPrevWindowState) {
      delete state.tvPrevWindowState[windowId];
      await Promise.all([
        chrome.storage.session.set({ tvPrevWindowState: state.tvPrevWindowState }),
        chrome.storage.local.set({ tvPrevWindowState: state.tvPrevWindowState }),
      ]);
    }
    if (win.state === "fullscreen") {
      updated = await chrome.windows.update(windowId, { state: restore });
    }
  }
  const fullscreen = updated.state === "fullscreen";
  await notifyTvFullscreen(windowId, fullscreen);
  return { ok: true, fullscreen, windowState: updated.state };
}

function validHttpUrl(raw) {
  try {
    const u = new URL(raw);
    return u.protocol === "https:" || u.protocol === "http:" ? u.toString() : null;
  } catch {
    return null;
  }
}

async function handleTvMode(msg, sender) {
  if (sender.id !== chrome.runtime.id || !sender.tab) return { ok: false, error: "Forbidden." };
  const sUrl = sender.url || "";
  if (!sUrl.startsWith(TV_HUB_EXT_URL) && !sUrl.startsWith(NEWTAB_URL)) {
    return { ok: false, error: "Forbidden." };
  }
  const tab = sender.tab;
  const cmd = msg.tvMode;

  if (cmd === "get-state") {
    const win = await chrome.windows.get(tab.windowId);
    return { ok: true, fullscreen: win.state === "fullscreen", windowState: win.state };
  }
  if (cmd === "set-fullscreen") {
    return setWindowFullscreen(tab.windowId, !!msg.fullscreen);
  }
  if (cmd === "toggle-fullscreen") {
    const win = await chrome.windows.get(tab.windowId);
    return setWindowFullscreen(tab.windowId, win.state !== "fullscreen");
  }
  if (cmd === "launch") {
    const url = validHttpUrl(msg.url);
    if (!url) return { ok: false, error: "Only http:// and https:// channel links can be opened." };
    const win = await chrome.windows.get(tab.windowId);
    let targetId = tab.id;
    if (msg.newTab) {
      const created = await chrome.tabs.create({ windowId: tab.windowId, url, active: true, index: tab.index + 1 });
      targetId = created.id;
    } else {
      await chrome.tabs.update(tab.id, { url });
    }
    await setTvTab(targetId, true);
    return { ok: true, tabId: targetId, fullscreen: win.state === "fullscreen" };
  }
  if (cmd === "exit") {
    return exitTvTab(tab);
  }
  return { ok: false, error: "Unknown TV mode command." };
}

async function exitTvTab(tab) {
  await setTvTab(tab.id, false);
  const { tvTabs } = await getTvState();
  const winTabs = await chrome.tabs.query({ windowId: tab.windowId }).catch(() => []);
  const anyOtherTv = winTabs.some((t) => t.id !== tab.id && tvTabs[t.id]);
  if (!anyOtherTv) {
    await setWindowFullscreen(tab.windowId, false).catch(() => {});
  }
  await chrome.tabs.update(tab.id, { url: "chrome://newtab/" });
  return { ok: true };
}

async function handleTvBar(msg, sender) {
  if (sender.id !== chrome.runtime.id || !sender.tab) return { ok: false, error: "Forbidden." };
  const tab = sender.tab;
  const cmd = msg.tvBar;
  const { tvTabs } = await getTvState();
  const active = !!tvTabs[tab.id];

  if (cmd === "status") {
    if (!active) return { ok: true, active: false, fullscreen: false };
    const win = await chrome.windows.get(tab.windowId);
    return { ok: true, active: true, fullscreen: win.state === "fullscreen" };
  }
  if (!active) return { ok: false, error: "This tab isn't in Entertainment Mode." };
  if (cmd === "hub") {
    await chrome.tabs.update(tab.id, { url: TV_HUB_URL });
    return { ok: true };
  }
  if (cmd === "toggle-fullscreen") {
    const win = await chrome.windows.get(tab.windowId);
    return setWindowFullscreen(tab.windowId, win.state !== "fullscreen");
  }
  if (cmd === "exit") {
    return exitTvTab(tab);
  }
  return { ok: false, error: "Unknown TV bar command." };
}

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!msg) return;
  if (typeof msg.tvMode === "string") {
    tvSerial(() => handleTvMode(msg, sender)).then(reply, (e) => reply({ ok: false, error: String((e && e.message) || e) }));
    return true;
  }
  if (typeof msg.tvBar === "string") {
    tvSerial(() => handleTvBar(msg, sender)).then(reply, (e) => reply({ ok: false, error: String((e && e.message) || e) }));
    return true;
  }
});

chrome.tabs.onRemoved.addListener((tabId) => {
  tvSerial(async () => {
    await setTvTab(tabId, false);
  });
});

chrome.tabs.onUpdated.addListener((tabId, change) => {
  if (!change.url) return;
  const isCleanNewtab = change.url.startsWith("chrome://newtab") && !change.url.includes("wolfweb=entertainment.html");
  if (change.url.startsWith(NEWTAB_URL) && !change.url.includes("wolfweb=entertainment.html") || isCleanNewtab) {
    tvSerial(async () => {
      await setTvTab(tabId, false);
    });
  }
});

chrome.windows.onRemoved.addListener((windowId) => {
  tvSerial(async () => {
    const { tvPrevWindowState } = await getTvState();
    if (windowId in tvPrevWindowState) {
      delete tvPrevWindowState[windowId];
      await Promise.all([
        chrome.storage.session.set({ tvPrevWindowState }),
        chrome.storage.local.set({ tvPrevWindowState }),
      ]);
    }
  });
});
