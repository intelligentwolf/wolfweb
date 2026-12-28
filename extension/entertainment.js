// WolfWeb Entertainment Mode — Firestick-style 10-foot TV launcher with curated subscription & free streaming channels,
// custom channel management, 2D keyboard/remote navigation, persistent window full screen, and clean exit controls.
(() => {
  const ACCESS_LABELS = {
    "free-nosignup": "Free · No signup",
    free: "Free",
    freemium: "Free + Paid",
    subscription: "Subscription",
    custom: "Custom",
  };

  const CATEGORIES = [
    { id: "all", label: "All" },
    { id: "favorites", label: "★ My Channels" },
    { id: "popular", label: "Popular Streaming" },
    { id: "free-nosignup", label: "Free — No Signup" },
    { id: "free-broadcast", label: "Free Broadcast & UK" },
    { id: "news-sport", label: "Live News & Sport" },
    { id: "music-gaming", label: "Music & Gaming" },
    { id: "custom", label: "Custom" },
  ];

  const DEFAULT_FAVORITES = [
    "prime-video",
    "netflix",
    "bbc-iplayer",
    "youtube",
    "pluto-tv",
    "tubi",
    "plex-free",
    "disney-plus",
  ];

  const BUILTIN_CHANNELS = [
    // Popular Streaming
    {
      id: "prime-video",
      name: "Prime Video",
      mark: "prime video",
      url: "https://www.primevideo.com",
      category: "popular",
      access: "freemium",
      color: "#0073a8",
      color2: "#0a2a47",
      desc: "Amazon Prime originals, films, live sport, and Amazon's free ad-supported Watch for Free catalogue.",
    },
    {
      id: "netflix",
      name: "Netflix",
      mark: "NETFLIX",
      url: "https://www.netflix.com",
      category: "popular",
      access: "subscription",
      color: "#b91c1c",
      color2: "#1c0909",
      desc: "Films, series, documentaries, and stand-up specials on demand.",
    },
    {
      id: "disney-plus",
      name: "Disney+",
      mark: "Disney+",
      url: "https://www.disneyplus.com",
      category: "popular",
      access: "subscription",
      color: "#1e40af",
      color2: "#091538",
      desc: "Disney, Pixar, Marvel, Star Wars, National Geographic, and Star originals.",
    },
    {
      id: "apple-tv",
      name: "Apple TV+",
      mark: "tv+",
      url: "https://tv.apple.com",
      category: "popular",
      access: "subscription",
      color: "#334155",
      color2: "#0f172a",
      desc: "Apple Originals drama, comedy, documentaries, and MLS live matches.",
    },
    {
      id: "paramount-plus",
      name: "Paramount+",
      mark: "Paramount+",
      url: "https://www.paramountplus.com",
      category: "popular",
      access: "subscription",
      color: "#0369a1",
      color2: "#082442",
      desc: "Paramount Pictures, CBS, Showtime, Star Trek, and blockbuster series.",
    },
    {
      id: "now-tv",
      name: "NOW",
      mark: "NOW",
      url: "https://www.nowtv.com",
      category: "popular",
      access: "subscription",
      color: "#0f766e",
      color2: "#082f2e",
      desc: "Sky Cinema, Sky Entertainment, and Sky Sports passes without a contract.",
    },
    {
      id: "crunchyroll",
      name: "Crunchyroll",
      mark: "crunchyroll",
      url: "https://www.crunchyroll.com",
      category: "popular",
      access: "freemium",
      color: "#c2410c",
      color2: "#3b1305",
      desc: "Anime simulcasts, classic series, and films with free ad-supported episodes and premium tiers.",
    },
    {
      id: "discovery-plus",
      name: "discovery+",
      mark: "discovery+",
      url: "https://www.discoveryplus.com",
      category: "popular",
      access: "freemium",
      color: "#1d4ed8",
      color2: "#0a1c4d",
      desc: "Documentaries, real-life series, motor sport, and TNT Sports add-ons.",
    },
    {
      id: "mubi",
      name: "MUBI",
      mark: "MUBI",
      url: "https://mubi.com",
      category: "popular",
      access: "subscription",
      color: "#312e81",
      color2: "#0f0d2b",
      desc: "Curated world cinema, festival winners, and restored classics.",
    },

    // Free Movies & Live TV — No Signup Required
    {
      id: "pluto-tv",
      name: "Pluto TV",
      mark: "pluto tv",
      url: "https://pluto.tv",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#4338ca",
      color2: "#171342",
      desc: "Hundreds of free live TV channels and on-demand films — watch immediately with no account.",
    },
    {
      id: "plex-free",
      name: "Plex Free TV",
      mark: "plex",
      url: "https://watch.plex.tv",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#b45309",
      color2: "#261404",
      desc: "Over 200 live TV channels and thousands of free movies on demand with no signup required.",
    },
    {
      id: "tubi",
      name: "Tubi",
      mark: "tubi",
      url: "https://tubitv.com",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#7e22ce",
      color2: "#290747",
      desc: "Large free library of movies, classic TV series, anime, and live channels (availability varies by region).",
    },
    {
      id: "rakuten-free",
      name: "Rakuten TV Free",
      mark: "Rakuten TV",
      url: "https://www.rakuten.tv",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#9f1239",
      color2: "#2e0814",
      desc: "Free ad-supported movies, documentaries, and FAST live channels across Europe.",
    },
    {
      id: "arte-tv",
      name: "ARTE.tv",
      mark: "arte",
      url: "https://www.arte.tv/en/",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#c2410c",
      color2: "#291007",
      desc: "Award-winning European documentaries, independent cinema, concerts, and culture — free with no login.",
    },
    {
      id: "youtube-free-movies",
      name: "YouTube Free Movies",
      mark: "YT Movies",
      url: "https://www.youtube.com/feed/storefront",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#b91c1c",
      color2: "#260808",
      desc: "Free with-ads feature films and full TV series hosted directly on YouTube.",
    },
    {
      id: "nasa-plus",
      name: "NASA+",
      mark: "NASA+",
      url: "https://plus.nasa.gov",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#1e3a8a",
      color2: "#08122e",
      desc: "Free, ad-free rocket launches, live ISS coverage, and space documentaries.",
    },
    {
      id: "internet-archive",
      name: "Internet Archive Films",
      mark: "ARCHIVE",
      url: "https://archive.org/details/feature_films",
      category: "free-nosignup",
      access: "free-nosignup",
      color: "#3f6212",
      color2: "#162108",
      desc: "Thousands of free public-domain classic feature films, silent cinema, and vintage TV.",
    },

    // Free Catch-Up & Broadcast TV
    {
      id: "bbc-iplayer",
      name: "BBC iPlayer",
      mark: "iPLAYER",
      url: "https://www.bbc.co.uk/iplayer",
      category: "free-broadcast",
      access: "free",
      color: "#be185d",
      color2: "#3b0720",
      desc: "Live BBC TV channels, box sets, films, and sport (free UK account & TV licence apply).",
    },
    {
      id: "itvx",
      name: "ITVX",
      mark: "ITVX",
      url: "https://www.itv.com",
      category: "free-broadcast",
      access: "freemium",
      color: "#15803d",
      color2: "#062b16",
      desc: "Live ITV channels, dramas, live sport, and free movies with ads (optional ad-free upgrade).",
    },
    {
      id: "channel-4",
      name: "Channel 4",
      mark: "4",
      url: "https://www.channel4.com",
      category: "free-broadcast",
      access: "freemium",
      color: "#0f766e",
      color2: "#072628",
      desc: "Live Channel 4, E4, More4, Film4, and classic UK comedy & drama box sets.",
    },
    {
      id: "channel-5",
      name: "5 (My5)",
      mark: "5",
      url: "https://www.channel5.com",
      category: "free-broadcast",
      access: "free",
      color: "#0284c7",
      color2: "#062840",
      desc: "Live Channel 5 streaming, dramas, documentaries, and catch-up box sets.",
    },
    {
      id: "u-uktv",
      name: "U (UKTV)",
      mark: "U",
      url: "https://u.co.uk",
      category: "free-broadcast",
      access: "free",
      color: "#1d4ed8",
      color2: "#0f172a",
      desc: "Free streaming from U&Dave, U&Drama, U&Yesterday, and U&W (formerly UKTV Play).",
    },
    {
      id: "roku-channel",
      name: "The Roku Channel",
      mark: "Roku",
      url: "https://therokuchannel.roku.com",
      category: "free-broadcast",
      access: "free-nosignup",
      color: "#6d28d9",
      color2: "#1f0c40",
      desc: "Free live TV, Roku Originals, and movies (availability varies by region).",
    },
    {
      id: "stv-player",
      name: "STV Player",
      mark: "STV",
      url: "https://player.stv.tv",
      category: "free-broadcast",
      access: "freemium",
      color: "#0369a1",
      color2: "#082740",
      desc: "Live STV channels, Scottish news, drama box sets, and free films across the UK.",
    },
    {
      id: "kanopy",
      name: "Kanopy",
      mark: "kanopy",
      url: "https://www.kanopy.com",
      category: "free-broadcast",
      access: "free",
      color: "#047857",
      color2: "#05261c",
      desc: "Ad-free cinema, indie films, and documentaries free with a participating public library card.",
    },

    // Free Live News & Sport
    {
      id: "sky-news-live",
      name: "Sky News Live",
      mark: "sky news",
      url: "https://news.sky.com/watch-live",
      category: "news-sport",
      access: "free-nosignup",
      color: "#b91c1c",
      color2: "#0e244d",
      desc: "Free 24/7 live UK and world breaking news broadcast directly in your browser.",
    },
    {
      id: "france-24",
      name: "France 24 Live",
      mark: "FRANCE 24",
      url: "https://www.france24.com/en/live",
      category: "news-sport",
      access: "free-nosignup",
      color: "#0369a1",
      color2: "#08243d",
      desc: "Free 24/7 international news stream in English with live world reports.",
    },
    {
      id: "dw-live",
      name: "DW News Live",
      mark: "DW",
      url: "https://www.dw.com/en/live-tv/channel-english",
      category: "news-sport",
      access: "free-nosignup",
      color: "#1e40af",
      color2: "#0c1c47",
      desc: "Free 24/7 Deutsche Welle English live news, business, and global documentaries.",
    },
    {
      id: "euronews-live",
      name: "Euronews Live",
      mark: "euronews.",
      url: "https://www.euronews.com/live",
      category: "news-sport",
      access: "free-nosignup",
      color: "#0284c7",
      color2: "#0a1f36",
      desc: "Free live European and international news coverage around the clock.",
    },
    {
      id: "red-bull-tv",
      name: "Red Bull TV",
      mark: "Red Bull TV",
      url: "https://www.redbull.com/int-en/discover",
      category: "news-sport",
      access: "free-nosignup",
      color: "#991b1b",
      color2: "#172554",
      desc: "Free live motorsport, mountain biking, cliff diving, music festivals, and adventure films.",
    },
    {
      id: "fifa-plus",
      name: "FIFA+",
      mark: "FIFA+",
      url: "https://www.plus.fifa.com",
      category: "news-sport",
      access: "free",
      color: "#075985",
      color2: "#082032",
      desc: "Free live football matches, World Cup archive highlights, and original documentaries.",
    },

    // Music & Gaming
    {
      id: "youtube",
      name: "YouTube",
      mark: "YouTube",
      url: "https://www.youtube.com",
      category: "music-gaming",
      access: "freemium",
      color: "#dc2626",
      color2: "#240707",
      desc: "Creators, live streams, tutorials, music videos, podcasts, and 4K documentaries.",
    },
    {
      id: "twitch",
      name: "Twitch",
      mark: "twitch",
      url: "https://www.twitch.tv",
      category: "music-gaming",
      access: "freemium",
      color: "#6d28d9",
      color2: "#1f0b3f",
      desc: "Live gaming, esports tournaments, music sessions, and talk shows.",
    },
    {
      id: "spotify",
      name: "Spotify",
      mark: "Spotify",
      url: "https://open.spotify.com",
      category: "music-gaming",
      access: "freemium",
      color: "#15803d",
      color2: "#062111",
      desc: "Music streaming, playlists, radio, and video podcasts on the big screen.",
    },
    {
      id: "youtube-music",
      name: "YouTube Music",
      mark: "YT Music",
      url: "https://music.youtube.com",
      category: "music-gaming",
      access: "freemium",
      color: "#be123c",
      color2: "#21060d",
      desc: "Albums, live performances, remixes, and radio mixes from YouTube.",
    },
    {
      id: "bbc-sounds",
      name: "BBC Sounds",
      mark: "SOUNDS",
      url: "https://www.bbc.co.uk/sounds",
      category: "music-gaming",
      access: "free",
      color: "#c2410c",
      color2: "#2d0e05",
      desc: "Live BBC radio stations, music mixes, and award-winning UK podcasts.",
    },
    {
      id: "soundcloud",
      name: "SoundCloud",
      mark: "SoundCloud",
      url: "https://soundcloud.com",
      category: "music-gaming",
      access: "freemium",
      color: "#ea580c",
      color2: "#2c1104",
      desc: "Independent artists, DJ sets, underground tracks, and electronic mixes.",
    },
  ];

  // ── State ────────────────────────────────────────────────────────────────────────────────────────────────────────
  let favorites = [];
  let customChannels = [];
  let activeFilter = "all";
  let searchQuery = "";
  let selectedId = null;
  let isFullscreen = false;
  let statusTimer = null;
  let modalReturnFocus = null;
  let pendingRemoveId = null;

  const $ = (id) => document.getElementById(id);

  // ── UI Helpers ───────────────────────────────────────────────────────────────────────────────────────────────────
  function showStatus(msg) {
    const el = $("status");
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(statusTimer);
    statusTimer = setTimeout(() => {
      el.hidden = true;
    }, 3200);
  }

  function showError(msg) {
    $("error-text").textContent = msg;
    $("error").hidden = false;
  }

  function clearError() {
    $("error").hidden = true;
    $("error-text").textContent = "";
  }

  function hostOf(url) {
    try {
      return new URL(url).hostname.replace(/^www\./, "");
    } catch {
      return url;
    }
  }

  function categoryLabel(catId) {
    const found = CATEGORIES.find((c) => c.id === catId);
    return found ? found.label.replace(/^★\s*/, "") : "Entertainment";
  }

  function allChannels() {
    return [...BUILTIN_CHANNELS, ...customChannels];
  }

  function findChannel(id) {
    return allChannels().find((c) => c.id === id) || null;
  }

  function darkerHex(hex) {
    const m = /^#?([0-9a-f]{6})$/i.exec(hex || "");
    if (!m) return "#12131c";
    const n = parseInt(m[1], 16);
    const r = Math.max(0, Math.floor(((n >> 16) & 255) * 0.28));
    const g = Math.max(0, Math.floor(((n >> 8) & 255) * 0.28));
    const b = Math.max(0, Math.floor((n & 255) * 0.28));
    return `#${((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1)}`;
  }

  function isValidChannelUrl(raw) {
    const trimmed = (raw || "").trim();
    if (!trimmed) return null;
    const candidate = /^[a-z][a-z0-9+.-]*:\/\//i.test(trimmed) ? trimmed : `https://${trimmed}`;
    try {
      const u = new URL(candidate);
      if (u.protocol !== "https:" && u.protocol !== "http:") return null;
      if (!u.hostname || !u.hostname.includes(".")) return null;
      return u.toString();
    } catch {
      return null;
    }
  }

  function tickClock() {
    $("tv-clock").textContent = new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
  }

  // ── Messaging with Background Worker ─────────────────────────────────────────────────────────────────────────────
  async function sendTvMode(payload) {
    try {
      const res = await chrome.runtime.sendMessage({ tvMode: payload.tvMode, ...payload });
      if (!res || res.ok === false) {
        throw new Error((res && res.error) || "WolfWeb didn't respond to that TV command.");
      }
      return res;
    } catch (e) {
      throw new Error((e && e.message) || "Couldn't reach WolfWeb's background service.");
    }
  }

  function updateFullscreenUI(on) {
    isFullscreen = !!on;
    const btn = $("fullscreen-btn");
    btn.setAttribute("aria-pressed", String(isFullscreen));
    $("fullscreen-icon").textContent = isFullscreen ? "🗗" : "⛶";
    $("fullscreen-label").textContent = isFullscreen ? "Exit full screen" : "Full screen";
  }

  async function syncWindowState() {
    try {
      const res = await sendTvMode({ tvMode: "get-state" });
      updateFullscreenUI(res.fullscreen);
    } catch (e) {
      console.error("WolfWeb TV state:", e);
    }
  }

  async function toggleFullscreen(forceState) {
    const target = typeof forceState === "boolean" ? forceState : !isFullscreen;
    try {
      const res = await sendTvMode({ tvMode: "set-fullscreen", fullscreen: target });
      updateFullscreenUI(res.fullscreen);
      clearError();
      showStatus(res.fullscreen ? "Full screen on. Press F11 or Esc to leave." : "Exited full screen.");
    } catch {
      // Fallback to native CEF IDC_FULLSCREEN command if chrome.windows.update isn't supported.
      try {
        const res = await fetch("wolfweb://app/api/browser/command?name=fullscreen", { cache: "no-store" });
        const body = await res.json().catch(() => null);
        if (!res.ok || !body || body.ok === false) {
          throw new Error((body && body.error) || `WolfWeb refused full screen (${res.status}).`);
        }
        updateFullscreenUI(target);
        clearError();
      } catch (err) {
        showError(`Couldn't switch full screen: ${err.message}`);
      }
    }
  }

  async function exitTvMode() {
    try {
      await sendTvMode({ tvMode: "exit" });
    } catch (e) {
      showError(`Couldn't exit Entertainment Mode: ${e.message}`);
    }
  }

  async function launchChannel(channel, newTab = false) {
    if (!channel) return;
    try {
      clearError();
      await sendTvMode({ tvMode: "launch", url: channel.url, newTab });
      if (newTab) showStatus(`Opened ${channel.name} in a new TV tab.`);
    } catch (e) {
      showError(`Couldn't open ${channel.name}: ${e.message}`);
    }
  }

  async function toggleFavorite(channelId) {
    const ch = findChannel(channelId);
    if (!ch) return;
    const idx = favorites.indexOf(channelId);
    const next = favorites.slice();
    if (idx === -1) next.unshift(channelId);
    else next.splice(idx, 1);
    try {
      await chrome.storage.local.set({ entertainmentFavorites: next });
      favorites = next;
      clearError();
      showStatus(idx === -1 ? `Pinned ${ch.name} to My Channels.` : `Removed ${ch.name} from My Channels.`);
      render(false);
      updateHero(ch);
    } catch (e) {
      showError(`Couldn't update My Channels: ${e.message}`);
    }
  }

  // ── Rendering ────────────────────────────────────────────────────────────────────────────────────────────────────
  function cardGradient(ch) {
    const c1 = ch.color || "#c41e1e";
    const c2 = ch.color2 || darkerHex(c1);
    return `linear-gradient(135deg, ${c1} 0%, ${c2} 100%)`;
  }

  function updateHero(channel) {
    const ch = channel || allChannels()[0];
    if (!ch) return;
    selectedId = ch.id;
    document.documentElement.style.setProperty("--hero-accent", ch.color || "#c41e1e");
    document.documentElement.style.setProperty("--hero-accent-2", ch.color2 || darkerHex(ch.color));

    const logo = $("hero-logo");
    logo.style.background = cardGradient(ch);
    logo.textContent = ch.mark || ch.name;

    const access = $("hero-access");
    access.className = `tv-badge badge-${ch.access || "custom"}`;
    access.textContent = ACCESS_LABELS[ch.access] || "Channel";

    $("hero-category").textContent = categoryLabel(ch.category);
    $("hero-title").textContent = ch.name;
    $("hero-desc").textContent = ch.desc || `Watch ${ch.name} at ${hostOf(ch.url)}.`;

    const isFav = favorites.includes(ch.id);
    const favBtn = $("hero-fav");
    favBtn.setAttribute("aria-pressed", String(isFav));
    $("hero-fav-icon").textContent = isFav ? "★" : "☆";
    $("hero-fav-label").textContent = isFav ? "Pinned in My Channels" : "Pin to My Channels";

    $("hero-remove").hidden = !ch.custom;

    document.querySelectorAll(".channel-card").forEach((el) => {
      el.classList.toggle("is-selected", el.dataset.id === ch.id);
    });
  }

  function renderFilters() {
    const bar = $("filter-bar");
    bar.replaceChildren(
      ...CATEGORIES.map((cat) => {
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "tv-pill nav-focusable";
        btn.dataset.filter = cat.id;
        btn.setAttribute("aria-pressed", String(activeFilter === cat.id));
        const label = cat.id === "favorites" ? `${cat.label} (${favorites.length})` : cat.label;
        btn.textContent = label;
        btn.addEventListener("click", () => {
          activeFilter = cat.id;
          renderFilters();
          render(false);
        });
        return btn;
      }),
    );
  }

  function buildChannelCard(ch) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = `channel-card nav-focusable${ch.id === selectedId ? " is-selected" : ""}`;
    btn.dataset.id = ch.id;
    btn.setAttribute("aria-label", `${ch.name} — ${ACCESS_LABELS[ch.access] || "Channel"}`);

    const art = document.createElement("div");
    art.className = "channel-art";
    art.style.background = cardGradient(ch);

    const artText = document.createElement("span");
    artText.className = "channel-art-text";
    artText.textContent = ch.mark || ch.name;
    art.appendChild(artText);

    if (favorites.includes(ch.id)) {
      const star = document.createElement("span");
      star.className = "channel-star";
      star.setAttribute("aria-hidden", "true");
      star.textContent = "★";
      art.appendChild(star);
    }

    const body = document.createElement("div");
    body.className = "channel-body";

    const titleRow = document.createElement("div");
    titleRow.className = "channel-title-row";
    const name = document.createElement("span");
    name.className = "channel-name";
    name.textContent = ch.name;
    titleRow.appendChild(name);

    const meta = document.createElement("div");
    meta.className = "channel-meta";
    const badge = document.createElement("span");
    badge.className = `tv-badge badge-${ch.access || "custom"}`;
    badge.textContent = ACCESS_LABELS[ch.access] || "Channel";
    const host = document.createElement("span");
    host.className = "channel-host";
    host.textContent = hostOf(ch.url);
    meta.append(badge, host);

    body.append(titleRow, meta);
    btn.append(art, body);

    btn.addEventListener("focus", () => updateHero(ch));
    btn.addEventListener("mouseenter", () => updateHero(ch));
    btn.addEventListener("click", () => launchChannel(ch, false));
    return btn;
  }

  function filteredRows() {
    const q = searchQuery.trim().toLowerCase();
    const matches = (ch) =>
      !q ||
      ch.name.toLowerCase().includes(q) ||
      (ch.desc || "").toLowerCase().includes(q) ||
      (ch.url || "").toLowerCase().includes(q) ||
      (ACCESS_LABELS[ch.access] || "").toLowerCase().includes(q) ||
      categoryLabel(ch.category).toLowerCase().includes(q);

    const rows = [];
    const byId = new Map(allChannels().map((c) => [c.id, c]));

    if (activeFilter === "favorites") {
      const list = favorites.map((id) => byId.get(id)).filter((c) => c && matches(c));
      if (list.length) rows.push({ id: "favorites", title: "My Channels", items: list });
      return rows;
    }

    if (activeFilter === "all") {
      if (!q) {
        const favList = favorites.map((id) => byId.get(id)).filter(Boolean);
        if (favList.length) rows.push({ id: "favorites", title: "★ My Channels", items: favList });
      }
      for (const cat of CATEGORIES) {
        if (cat.id === "all" || cat.id === "favorites") continue;
        const items = allChannels().filter((c) => c.category === cat.id && matches(c));
        if (items.length) rows.push({ id: cat.id, title: cat.label, items });
      }
      return rows;
    }

    const cat = CATEGORIES.find((c) => c.id === activeFilter);
    const items = allChannels().filter((c) => c.category === activeFilter && matches(c));
    if (items.length) rows.push({ id: activeFilter, title: cat ? cat.label : "Channels", items });
    return rows;
  }

  function render(focusFirstCard = false) {
    const rowsEl = $("rows");
    const rows = filteredRows();
    rowsEl.replaceChildren();

    for (const row of rows) {
      const section = document.createElement("section");
      section.className = "tv-row";
      section.setAttribute("aria-label", row.title.replace(/^★\s*/, ""));

      const head = document.createElement("div");
      head.className = "tv-row-head";
      const h2 = document.createElement("h2");
      h2.className = "tv-row-title";
      h2.textContent = row.title;
      const count = document.createElement("span");
      count.className = "tv-row-count";
      count.textContent = `${row.items.length} ${row.items.length === 1 ? "channel" : "channels"}`;
      head.append(h2, count);

      const grid = document.createElement("div");
      grid.className = "tv-grid";
      for (const ch of row.items) grid.appendChild(buildChannelCard(ch));

      section.append(head, grid);
      rowsEl.appendChild(section);
    }

    const hasRows = rows.length > 0;
    $("empty-state").hidden = hasRows;
    if (hasRows) {
      const flat = rows.flatMap((r) => r.items);
      const keep = flat.find((c) => c.id === selectedId) || flat[0];
      updateHero(keep);
      if (focusFirstCard) {
        const first = rowsEl.querySelector(".channel-card");
        if (first) first.focus({ preventScroll: true });
      }
    }
  }

  // ── Modals (accessible dialog & alertdialog with focus trap + Escape) ────────────────────────────────────────────
  function openModal(backdropEl, focusEl, returnTo) {
    modalReturnFocus = returnTo || document.activeElement;
    backdropEl.hidden = false;
    if (focusEl) focusEl.focus();
  }

  function closeModal(backdropEl) {
    backdropEl.hidden = true;
    if (modalReturnFocus && typeof modalReturnFocus.focus === "function" && modalReturnFocus.isConnected) {
      modalReturnFocus.focus();
    }
    modalReturnFocus = null;
  }

  function openModalEl() {
    if (!$("add-modal").hidden) return $("add-modal");
    if (!$("remove-modal").hidden) return $("remove-modal");
    return null;
  }

  function trapFocus(e, container) {
    const focusables = [...container.querySelectorAll('button:not([disabled]):not([hidden]), input:not([disabled]), select:not([disabled]), [tabindex]:not([tabindex="-1"])')]
      .filter((el) => el.offsetParent !== null);
    if (!focusables.length) return;
    const first = focusables[0];
    const last = focusables[focusables.length - 1];
    if (e.shiftKey && document.activeElement === first) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && document.activeElement === last) {
      e.preventDefault();
      first.focus();
    }
  }

  function clearAddValidation() {
    for (const [inputId, errId] of [["custom-name", "custom-name-err"], ["custom-url", "custom-url-err"]]) {
      $(inputId).removeAttribute("aria-invalid");
      $(errId).textContent = "";
      $(errId).hidden = true;
    }
  }

  function openAddDialog(trigger) {
    $("add-form").reset();
    $("custom-color").value = "#c41e1e";
    clearAddValidation();
    openModal($("add-modal"), $("custom-name"), trigger);
  }

  function openRemoveDialog(channel, trigger) {
    if (!channel || !channel.custom) return;
    pendingRemoveId = channel.id;
    $("remove-modal-desc").textContent = `This will remove "${channel.name}" from your custom channels.`;
    openModal($("remove-modal"), $("remove-cancel"), trigger);
  }

  async function saveCustomChannel(e) {
    e.preventDefault();
    clearAddValidation();

    const name = $("custom-name").value.trim();
    const rawUrl = $("custom-url").value.trim();
    const validUrl = isValidChannelUrl(rawUrl);
    let firstBad = null;

    if (!name) {
      $("custom-name").setAttribute("aria-invalid", "true");
      $("custom-name-err").textContent = "Enter a name for the channel.";
      $("custom-name-err").hidden = false;
      firstBad = firstBad || $("custom-name");
    }
    if (!validUrl) {
      $("custom-url").setAttribute("aria-invalid", "true");
      $("custom-url-err").textContent = "Enter a valid web address (e.g. https://example.com).";
      $("custom-url-err").hidden = false;
      firstBad = firstBad || $("custom-url");
    }
    if (firstBad) {
      firstBad.focus();
      return;
    }

    const id = `custom-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 6)}`;
    const channel = {
      id,
      name,
      mark: name.length > 14 ? name.slice(0, 14).trim() : name,
      url: validUrl,
      category: $("custom-category").value || "custom",
      access: $("custom-access").value || "custom",
      color: $("custom-color").value || "#c41e1e",
      color2: darkerHex($("custom-color").value || "#c41e1e"),
      desc: $("custom-desc").value.trim() || `Custom channel at ${hostOf(validUrl)}.`,
      custom: true,
    };

    const nextCustom = [channel, ...customChannels];
    const nextFavs = favorites.includes(id) ? favorites : [id, ...favorites];
    try {
      await chrome.storage.local.set({ entertainmentCustom: nextCustom, entertainmentFavorites: nextFavs });
      customChannels = nextCustom;
      favorites = nextFavs;
      selectedId = id;
      closeModal($("add-modal"));
      clearError();
      renderFilters();
      render(false);
      updateHero(channel);
      showStatus(`Added ${channel.name} and pinned it to My Channels.`);
    } catch (err) {
      showError(`Couldn't save ${channel.name}: ${err.message}`);
    }
  }

  async function confirmRemoveChannel() {
    const targetId = pendingRemoveId;
    pendingRemoveId = null;
    if (!targetId) {
      closeModal($("remove-modal"));
      return;
    }
    const removed = findChannel(targetId);
    const nextCustom = customChannels.filter((c) => c.id !== targetId);
    const nextFavs = favorites.filter((id) => id !== targetId);
    try {
      await chrome.storage.local.set({ entertainmentCustom: nextCustom, entertainmentFavorites: nextFavs });
      customChannels = nextCustom;
      favorites = nextFavs;
      closeModal($("remove-modal"));
      clearError();
      renderFilters();
      render(true);
      showStatus(removed ? `Removed ${removed.name}.` : "Channel removed.");
    } catch (err) {
      closeModal($("remove-modal"));
      showError(`Couldn't remove channel: ${err.message}`);
    }
  }

  // ── 2D Spatial Arrow-Key (Firestick Remote) Navigation ───────────────────────────────────────────────────────────
  function moveFocus(dir) {
    const candidates = [...document.querySelectorAll(".nav-focusable")].filter((el) => {
      if (el.hidden || el.disabled || el.offsetParent === null) return false;
      return true;
    });
    if (!candidates.length) return;

    const current = document.activeElement;
    if (!current || !candidates.includes(current)) {
      const firstCard = document.querySelector(".channel-card");
      (firstCard || candidates[0]).focus({ preventScroll: true });
      return;
    }

    const r0 = current.getBoundingClientRect();
    const cx0 = r0.left + r0.width / 2;
    const cy0 = r0.top + r0.height / 2;
    const sameRowBand = Math.max(24, r0.height * 0.55);

    let best = null;
    let bestScore = Infinity;

    for (const el of candidates) {
      if (el === current) continue;
      const r = el.getBoundingClientRect();
      const cx = r.left + r.width / 2;
      const cy = r.top + r.height / 2;
      const dx = cx - cx0;
      const dy = cy - cy0;

      if (dir === "ArrowLeft" || dir === "ArrowRight") {
        if (Math.abs(dy) > sameRowBand) continue;
        if (dir === "ArrowLeft" && dx >= -6) continue;
        if (dir === "ArrowRight" && dx <= 6) continue;
        const score = Math.abs(dx) + Math.abs(dy) * 3;
        if (score < bestScore) {
          bestScore = score;
          best = el;
        }
      } else {
        if (Math.abs(dy) <= sameRowBand) continue;
        if (dir === "ArrowUp" && dy >= -8) continue;
        if (dir === "ArrowDown" && dy <= 8) continue;
        const score = Math.abs(dy) * 2.2 + Math.abs(dx);
        if (score < bestScore) {
          bestScore = score;
          best = el;
        }
      }
    }

    if (best) {
      best.focus({ preventScroll: true });
      best.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "nearest" });
    }
  }

  // ── Event Wiring ─────────────────────────────────────────────────────────────────────────────────────────────────
  function isTypingInField(el) {
    return !!el && (el.tagName === "INPUT" || el.tagName === "TEXTAREA" || el.tagName === "SELECT" || el.isContentEditable);
  }

  $("fullscreen-btn").addEventListener("click", () => toggleFullscreen());
  $("exit-btn").addEventListener("click", () => exitTvMode());
  $("add-channel-btn").addEventListener("click", (e) => openAddDialog(e.currentTarget));
  $("empty-add").addEventListener("click", (e) => openAddDialog(e.currentTarget));
  $("empty-clear").addEventListener("click", () => {
    searchQuery = "";
    activeFilter = "all";
    $("channel-search").value = "";
    renderFilters();
    render(true);
  });
  $("error-dismiss").addEventListener("click", clearError);

  $("hero-watch").addEventListener("click", () => launchChannel(findChannel(selectedId), false));
  $("hero-newtab").addEventListener("click", () => launchChannel(findChannel(selectedId), true));
  $("hero-fav").addEventListener("click", () => toggleFavorite(selectedId));
  $("hero-remove").addEventListener("click", (e) => openRemoveDialog(findChannel(selectedId), e.currentTarget));

  $("channel-search").addEventListener("input", (e) => {
    searchQuery = e.target.value;
    render(false);
  });

  $("add-form").addEventListener("submit", saveCustomChannel);
  $("add-close").addEventListener("click", () => closeModal($("add-modal")));
  $("add-cancel").addEventListener("click", () => closeModal($("add-modal")));
  $("add-modal").addEventListener("click", (e) => {
    if (e.target === $("add-modal")) closeModal($("add-modal"));
  });

  $("remove-cancel").addEventListener("click", () => {
    pendingRemoveId = null;
    closeModal($("remove-modal"));
  });
  $("remove-confirm").addEventListener("click", confirmRemoveChannel);
  $("remove-modal").addEventListener("click", (e) => {
    if (e.target === $("remove-modal")) {
      pendingRemoveId = null;
      closeModal($("remove-modal"));
    }
  });

  document.addEventListener("keydown", (e) => {
    const modal = openModalEl();
    if (modal) {
      if (e.key === "Escape") {
        e.preventDefault();
        pendingRemoveId = null;
        closeModal(modal);
      } else if (e.key === "Tab") {
        trapFocus(e, modal);
      }
      return;
    }

    if (e.key === "F11") {
      e.preventDefault();
      toggleFullscreen();
      return;
    }

    if (e.key === "Escape") {
      e.preventDefault();
      if (searchQuery) {
        searchQuery = "";
        $("channel-search").value = "";
        render(false);
      } else if (isFullscreen) {
        toggleFullscreen(false);
      } else {
        exitTvMode();
      }
      return;
    }

    if (isTypingInField(document.activeElement)) {
      if (e.key === "ArrowDown" && document.activeElement === $("channel-search")) {
        e.preventDefault();
        const first = document.querySelector(".tv-pill, .channel-card");
        if (first) first.focus();
      }
      return;
    }

    if (e.key === "/") {
      e.preventDefault();
      $("channel-search").focus();
      return;
    }

    if ((e.key === "f" || e.key === "F") && !e.ctrlKey && !e.metaKey && !e.altKey) {
      e.preventDefault();
      toggleFullscreen();
      return;
    }

    if ((e.key === "s" || e.key === "S") && !e.ctrlKey && !e.metaKey && !e.altKey) {
      const card = document.activeElement && document.activeElement.closest(".channel-card");
      if (card && card.dataset.id) {
        e.preventDefault();
        toggleFavorite(card.dataset.id);
      }
      return;
    }

    if (e.key === "ArrowLeft" || e.key === "ArrowRight" || e.key === "ArrowUp" || e.key === "ArrowDown") {
      e.preventDefault();
      moveFocus(e.key);
    }
  });

  // React if another tab or window updates favourites / custom channels.
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area !== "local") return;
    let changed = false;
    if (changes.entertainmentFavorites) {
      favorites = Array.isArray(changes.entertainmentFavorites.newValue)
        ? changes.entertainmentFavorites.newValue
        : DEFAULT_FAVORITES.slice();
      changed = true;
    }
    if (changes.entertainmentCustom) {
      customChannels = Array.isArray(changes.entertainmentCustom.newValue) ? changes.entertainmentCustom.newValue : [];
      changed = true;
    }
    if (changed) {
      renderFilters();
      render(false);
    }
  });

  window.addEventListener("resize", () => {
    syncWindowState();
  });

  // ── Init ─────────────────────────────────────────────────────────────────────────────────────────────────────────
  async function init() {
    tickClock();
    setInterval(tickClock, 15000);

    try {
      const stored = await chrome.storage.local.get({
        entertainmentFavorites: null,
        entertainmentCustom: [],
      });
      if (Array.isArray(stored.entertainmentFavorites)) {
        favorites = stored.entertainmentFavorites;
      } else {
        favorites = DEFAULT_FAVORITES.slice();
        await chrome.storage.local.set({ entertainmentFavorites: favorites });
      }
      customChannels = Array.isArray(stored.entertainmentCustom) ? stored.entertainmentCustom : [];
    } catch (e) {
      favorites = DEFAULT_FAVORITES.slice();
      customChannels = [];
      showError(`Couldn't load saved channels: ${e.message}`);
    }

    renderFilters();
    render(true);
    await syncWindowState();

    if (location.hash === "#fullscreen") {
      history.replaceState(null, "", location.pathname);
      await toggleFullscreen(true);
    }
  }

  // Export catalogue metadata for automated checks if running in a non-browser context.
  if (typeof window !== "undefined") {
    window.__WOLFWEB_ENTERTAINMENT__ = { BUILTIN_CHANNELS, DEFAULT_FAVORITES, CATEGORIES, isValidChannelUrl };
  }

  init();
})();
