// Pinned tabs are kept for good: WolfWeb keeps the list of pinned tabs (chrome.storage.local "pinnedTabs") and pins
// them again in the first window each time WolfWeb starts, whatever the startup setting — the home page or the last
// session (WolfWeb's Rust side doesn't know which tabs are pinned; only the tabs API does).
//
// Each pinned tab is remembered by the page it was PINNED ON (its home), not by wherever it has wandered since. Seen on
// Paul's profile (9 Nov 2026): the list stored each tab's current address, so a pinned tab that had moved on to a
// sign-in page, a comment thread or a redirect came back there, and the address it had passed through stayed on the
// list as a page "not open now" — each start added another pinned tab (6 pinned tabs grew to 10 in two starts, two of
// them Microsoft sign-in pages). Where the tab last was is kept beside it ("pinnedLast", home → last address) only so
// that a tab the last session reopened at that page is recognised and pinned, not opened a second time.
//
// The list loses a page when the user either UNPINS it or CLOSES that tab (removeInfo.isWindowClosing === false).
// Closing a whole browser window or quitting WolfWeb (removeInfo.isWindowClosing === true) preserves the open pinned
// tabs so they come back at the next start. Pages on the list that aren't open now are kept, after the pinned tabs
// that are, in their old order.
//
// - Restoring runs once per browser start (chrome.storage.session is cleared when the browser restarts; the service
//   worker itself can stop and start again in the middle of a session). Until it has, nothing is saved.
// - Which pinned tab has which home is kept in chrome.storage.session ("pinnedKnown", tab id → home), so an unpin after
//   the worker restarted still takes the right page off the list.
// - Private (incognito) tabs are never remembered.
// - adopt(urls) pins pages brought in from another browser (import.html, Vivaldi's pinned tabs) and adds them to the
//   list; a page whose site already has a pinned tab here is left out, so nothing comes in twice.
// eslint-disable-next-line no-unused-vars
const WOLFWEB_PINNED = (() => {
  const SAVE_DELAY_MS = 500;
  // How long after an "unpinned" event the tab must still be open to count as unpinned (see listen()). Chromium sends
  // the tab's onRemoved straight after; 1 s leaves room for a busy worker.
  const UNPIN_CHECK_MS = 1000;
  let saveTimer = null;
  let removedSoon = []; // homes the user unpinned since the last save
  const unpinTimers = new Map(); // tab id → timeout confirming a real unpin
  const closingHomes = new Map(); // tab id → { home, lastUrl } captured on Chromium's pre-close unpin event
  let queue = Promise.resolve(); // storage updates, one at a time

  const serially = (job) => (queue = queue.then(job, job));
  const urlOf = (t) => t.pendingUrl || t.url || "";
  const strings = (v) => (Array.isArray(v) ? v : []).filter((u) => typeof u === "string" && u);

  async function restored() {
    const { pinnedRestored } = await chrome.storage.session.get({ pinnedRestored: false });
    return pinnedRestored;
  }

  async function getKnown() {
    const { pinnedKnown } = await chrome.storage.session.get({ pinnedKnown: {} });
    return pinnedKnown || {};
  }

  /** The pinned tabs now (non-private), in window then tab order. */
  async function currentTabs() {
    const windows = await chrome.windows.getAll({ populate: true, windowTypes: ["normal"] });
    const tabs = [];
    for (const w of windows) {
      if (w.incognito) continue;
      for (const t of w.tabs) if (t.pinned && urlOf(t)) tabs.push(t);
    }
    return tabs;
  }

  /** Remove one occurrence of each of `urls` from `list`. */
  function without(list, urls) {
    const out = list.slice();
    for (const u of urls) {
      const i = out.indexOf(u);
      if (i !== -1) out.splice(i, 1);
    }
    return out;
  }

  /** The open pinned tabs' homes in order, then the saved homes that aren't open, in their saved order. */
  function merge(open, saved) {
    return open.concat(without(saved, open));
  }

  function saveSoon(removed = []) {
    removedSoon.push(...removed);
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => {
      const gone = removedSoon;
      removedSoon = [];
      serially(async () => {
        try {
          if (!(await restored())) return; // the list from last time hasn't been put back yet
          const tabs = await currentTabs();
          const { pinnedTabs, pinnedLast } = await chrome.storage.local.get({ pinnedTabs: [], pinnedLast: {} });
          const saved = without(strings(pinnedTabs), gone);
          const known = await getKnown();
          const nowKnown = {};
          const last = {};
          for (const t of tabs) {
            // A pinned tab with no home yet (pinned while the worker was stopped) has its address now as its home.
            const home = known[t.id] || urlOf(t);
            nowKnown[t.id] = home;
            last[home] = urlOf(t);
          }
          const list = merge(tabs.map((t) => nowKnown[t.id]), saved);
          // Where each closed pinned tab last was is kept until it's unpinned; homes no longer on the list are dropped.
          const keepLast = {};
          for (const home of list) {
            if (last[home]) keepLast[home] = last[home];
            else if (pinnedLast && typeof pinnedLast[home] === "string") keepLast[home] = pinnedLast[home];
          }
          await chrome.storage.local.set({ pinnedTabs: list, pinnedLast: keepLast });
          await chrome.storage.session.set({ pinnedKnown: nowKnown });
        } catch (e) {
          console.error("WolfWeb pinned tabs:", e);
        }
      });
    }, SAVE_DELAY_MS);
  }

  /** The first normal, non-private window, waiting for one to open if there's none yet. */
  async function firstWindow() {
    const pick = async () => {
      const windows = await chrome.windows.getAll({ populate: true, windowTypes: ["normal"] });
      return windows.find((w) => !w.incognito) || null;
    };
    const now = await pick();
    if (now) return now;
    return new Promise((resolve) => {
      const onCreated = async (w) => {
        if (w.type !== "normal" || w.incognito) return;
        chrome.windows.onCreated.removeListener(onCreated);
        resolve(await chrome.windows.get(w.id, { populate: true }));
      };
      chrome.windows.onCreated.addListener(onCreated);
    });
  }

  /**
   * Pin `homes` in window `w` from index `at` on: a tab already open there at the home or at its last address is
   * pinned where it is, otherwise the home opens as a new pinned tab. Records each tab's home in `known`.
   */
  async function pinInto(w, homes, last, known, at) {
    const taken = new Set(Object.keys(known).map(Number));
    let index = at;
    for (const home of homes) {
      const was = last[home];
      const open = w.tabs.find((t) => !taken.has(t.id) && (urlOf(t) === home || (was && urlOf(t) === was)));
      let id;
      if (open) {
        id = open.id;
        await chrome.tabs.update(id, { pinned: true });
        await chrome.tabs.move(id, { index });
      } else {
        id = (await chrome.tabs.create({ windowId: w.id, url: home, pinned: true, index, active: false })).id;
      }
      taken.add(id);
      known[id] = home;
      index += 1;
    }
  }

  /** Remove one occurrence of `home` immediately from stored pinned state (must run inside serially). */
  async function dropHomeFromStorage(home, closedUrls = []) {
    removedSoon = without(removedSoon, [home]);
    const { pinnedTabs, pinnedLast, recentlyClosedPinned } = await chrome.storage.local.get({
      pinnedTabs: [],
      pinnedLast: {},
      recentlyClosedPinned: [],
    });
    const nextList = without(strings(pinnedTabs), [home]);
    const keepLast = {};
    for (const h of nextList) {
      if (pinnedLast && typeof pinnedLast[h] === "string") keepLast[h] = pinnedLast[h];
    }
    const nextClosed = [...new Set([...strings(recentlyClosedPinned), ...strings(closedUrls)])];
    await chrome.storage.local.set({ pinnedTabs: nextList, pinnedLast: keepLast, recentlyClosedPinned: nextClosed });
  }

  /** Forget URLs from recentlyClosedPinned if the user intentionally revisits or re-pins them (runs inside serially). */
  async function clearRecentlyClosed(urls) {
    const targets = new Set(strings(urls));
    if (!targets.size) return;
    const { recentlyClosedPinned } = await chrome.storage.local.get({ recentlyClosedPinned: [] });
    const prev = strings(recentlyClosedPinned);
    const next = prev.filter((u) => !targets.has(u));
    if (next.length !== prev.length) {
      await chrome.storage.local.set({ recentlyClosedPinned: next });
    }
  }

  /** Put last run's pinned tabs back (once per browser start), and drop any stale closed-pinned ghost tabs. */
  function restore() {
    return serially(async () => {
      if (await restored()) return;
      const { pinnedTabs, pinnedLast, recentlyClosedPinned } = await chrome.storage.local.get({
        pinnedTabs: [],
        pinnedLast: {},
        recentlyClosedPinned: [],
      });
      const saved = strings(pinnedTabs);
      const closed = strings(recentlyClosedPinned);
      if (closed.length) await chrome.storage.local.set({ recentlyClosedPinned: [] });
      const known = {};
      if (saved.length || closed.length) {
        const w = await firstWindow();
        if (saved.length) await pinInto(w, saved, pinnedLast || {}, known, 0);
        if (closed.length) {
          const refreshed = await chrome.windows.get(w.id, { populate: true });
          const claimed = new Set(Object.keys(known).map(Number));
          const closedSet = new Set(closed);
          const staleIds = refreshed.tabs
            .filter((t) => !t.pinned && !claimed.has(t.id) && closedSet.has(urlOf(t)))
            .map((t) => t.id);
          if (staleIds.length) {
            if (staleIds.length >= refreshed.tabs.length) {
              await chrome.tabs.create({ windowId: w.id, url: chrome.runtime.getURL("newtab.html"), active: true });
            }
            await chrome.tabs.remove(staleIds).catch(() => {});
          }
        }
      }
      await chrome.storage.session.set({ pinnedKnown: known, pinnedRestored: true });
    }).then(() => saveSoon());
  }

  /** The site of an address ("https://example.com:8443"), or "" for one that has none. */
  function siteOf(url) {
    try {
      const u = new URL(url);
      return /^https?:$/.test(u.protocol) ? u.origin : "";
    } catch {
      return "";
    }
  }

  /**
   * Pin pages brought in from another browser, after the pinned tabs already here, and keep them on the list. Pages
   * whose site already has a pinned tab here, and repeats, are left out. → { added, skipped }.
   */
  function adopt(urls) {
    return serially(async () => {
      const { pinnedTabs } = await chrome.storage.local.get({ pinnedTabs: [] });
      const known = await getKnown();
      const here = new Set([...strings(pinnedTabs), ...Object.values(known)].map(siteOf).filter(Boolean));
      const seen = new Set();
      const fresh = [];
      let skipped = 0;
      for (const u of strings(urls)) {
        const site = siteOf(u);
        if (!site || seen.has(u) || here.has(site)) {
          skipped += 1;
          continue;
        }
        seen.add(u);
        fresh.push(u);
      }
      if (fresh.length) {
        const w = await firstWindow();
        const pinnedNow = w.tabs.filter((t) => t.pinned).length;
        await pinInto(w, fresh, {}, known, pinnedNow);
        await chrome.storage.session.set({ pinnedKnown: known });
        await chrome.storage.local.set({ pinnedTabs: merge(strings(pinnedTabs), fresh) });
      }
      return { added: fresh.length, skipped };
    }).finally(() => saveSoon());
  }

  /** The user really unpinned tab `id` (it's still open and not pinned): its home comes off the list. */
  function confirmUnpin(id, home) {
    unpinTimers.delete(id);
    closingHomes.delete(id);
    chrome.tabs.get(id).then(
      (t) => {
        if (t.pinned) return; // pinned again meanwhile
        serially(async () => {
          const known = await getKnown();
          delete known[id];
          await chrome.storage.session.set({ pinnedKnown: known });
          if (home && (await restored())) await dropHomeFromStorage(home, []);
        });
      },
      () => {}, // closed: handled by onRemoved
    );
  }

  function listen() {
    chrome.tabs.onUpdated.addListener((id, change, tab) => {
      if (tab.incognito) return;
      if (change.pinned === false) {
        // Chromium reports a pinned tab that is CLOSING as unpinned first (onUpdated {pinned: false}, then onRemoved —
        // seen 9 Nov 2026, chrome.tabs.remove on a pinned tab), and so for every pinned tab of a window being closed.
        // We stash the tab's home here so onRemoved knows it was pinned, and only treat it as an unpin if it's still
        // open and unpinned a moment later.
        serially(async () => {
          const known = await getKnown();
          const lastUrl = urlOf(tab);
          const home = known[id] || lastUrl;
          closingHomes.set(id, { home, lastUrl });
          const existing = unpinTimers.get(id);
          if (existing) clearTimeout(existing);
          unpinTimers.set(id, setTimeout(() => confirmUnpin(id, home), UNPIN_CHECK_MS));
        });
      } else if (change.pinned === true) {
        // Pinned: the page it shows now is its home (a tab WolfWeb pinned itself already has one).
        serially(async () => {
          const existing = unpinTimers.get(id);
          if (existing) {
            clearTimeout(existing);
            unpinTimers.delete(id);
          }
          closingHomes.delete(id);
          const known = await getKnown();
          const url = urlOf(tab);
          if (!known[id]) known[id] = url;
          await chrome.storage.session.set({ pinnedKnown: known });
          await clearRecentlyClosed([known[id], url]);
        }).then(() => saveSoon());
      } else if (change.url) {
        const url = urlOf(tab);
        if (url) serially(() => clearRecentlyClosed([url]));
        // Moved on to another page: its home stays; where it is now is noted (pinnedLast).
        if (tab.pinned) saveSoon();
      }
    });
    // Closing an individual pinned tab removes it from the list (and marks it recently closed in case the browser
    // quits before the Rust session file debounce finishes). Closing a whole window preserves open pinned tabs.
    chrome.tabs.onRemoved.addListener((id, removeInfo) => {
      serially(async () => {
        const timer = unpinTimers.get(id);
        if (timer) {
          clearTimeout(timer);
          unpinTimers.delete(id);
        }
        const candidate = closingHomes.get(id);
        closingHomes.delete(id);
        const known = await getKnown();
        const { pinnedLast } = await chrome.storage.local.get({ pinnedLast: {} });
        const home = known[id] || (candidate && candidate.home) || "";
        const lastUrl = (candidate && candidate.lastUrl) || (home && pinnedLast && pinnedLast[home]) || "";
        if (id in known) {
          delete known[id];
          await chrome.storage.session.set({ pinnedKnown: known });
        }
        const isWindowClosing = !!(removeInfo && removeInfo.isWindowClosing);
        if (!isWindowClosing && home && (await restored())) {
          await dropHomeFromStorage(home, [home, lastUrl].filter(Boolean));
        }
      });
    });
    chrome.tabs.onMoved.addListener(() => saveSoon());
    chrome.tabs.onAttached.addListener(() => saveSoon());
    chrome.tabs.onDetached.addListener(() => saveSoon());
  }

  return { restore, listen, adopt };
})();
