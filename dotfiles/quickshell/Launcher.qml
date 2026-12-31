import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
  id: root

  property bool shown: false
  property int activeTab: 0 // 0 = Apps, 1 = Bookmarks, 2 = Themes, 3 = Power
  property string query: ""
  property var usageStats: ({ apps: {}, bookmarks: {}, themes: {}, power: {} })
  property var sortUsage: ({ apps: {}, bookmarks: {}, themes: {}, power: {} })
  property real sortNow: Date.now()

  readonly property int tabCount: 4
  readonly property string configDir: Theme.configDir
  readonly property string bookmarksSeedPath: Theme.dataDir + "/bookmarks.json"
  readonly property string bookmarksStatePath: Theme.stateDir + "/bookmarks.json"
  readonly property string powerActionsFilePath: Theme.dataDir + "/power-actions.json"
  readonly property string faviconFetcher: configDir + "/fetch-favicons.sh"
  readonly property string faviconCacheDir: Theme.stateDir + "/favicons"
  property var cachedFavicons: ({})
  property bool stateBookmarksChecked: false
  property bool stateBookmarksLoaded: false
  property bool seedBookmarksLoaded: false
  property string seedBookmarksRaw: ""
  property bool addingBookmark: false
  property var pendingBookmark: null
  property string addBookmarkStatus: ""
  readonly property color tabAccent: root.activeTab === 3 ? Theme.danger : Theme.accent
  readonly property string searchPlaceholder: {
    if (root.activeTab === 1) return "Search bookmarks...";
    if (root.activeTab === 2) return "Search themes...";
    if (root.activeTab === 3) return "Search power actions...";
    return "Search apps...";
  }
  readonly property int activeResultCount: {
    if (root.activeTab === 1) return root.filteredBookmarks.length;
    if (root.activeTab === 2) return root.filteredThemes.length;
    if (root.activeTab === 3) return root.filteredPowerActions.length;
    return root.filteredApps.length;
  }

  FileView {
    id: usageFile
    path: Theme.stateDir + "/launcher-usage.json"
    preload: true
    printErrors: false

    onLoaded: {
      try {
        const parsed = JSON.parse(text());
        root.usageStats = root.cloneUsage(parsed);
        if (!root.shown) {
          root.refreshSortUsage();
        }
      } catch (e) {
        // Ignore malformed or empty usage file
      }
    }
  }

  Process {
    id: faviconSyncProc
    stdout: StdioCollector {
      onStreamFinished: root.mergeCachedFavicons(text)
    }
  }

  Process {
    id: addBookmarkProc
    stdout: StdioCollector {
      onStreamFinished: root.finishAddBookmark(text)
    }
  }

  property var bookmarks: []

  FileView {
    id: stateBookmarksFile
    path: root.bookmarksStatePath
    preload: true
    printErrors: false

    onLoaded: {
      const ok = root.loadBookmarks(text());
      root.stateBookmarksChecked = true;
      root.stateBookmarksLoaded = ok;
      if (!ok) {
        root.maybeApplySeedBookmarks();
      }
    }

    onLoadFailed: {
      root.stateBookmarksChecked = true;
      root.stateBookmarksLoaded = false;
      root.maybeApplySeedBookmarks();
    }
  }

  FileView {
    id: seedBookmarksFile
    path: root.bookmarksSeedPath
    preload: true
    printErrors: false

    onLoaded: {
      root.seedBookmarksRaw = text();
      root.seedBookmarksLoaded = true;
      root.maybeApplySeedBookmarks();
    }
  }

  property var powerActions: []

  FileView {
    id: powerActionsFile
    path: root.powerActionsFilePath
    preload: true
    printErrors: false

    onLoaded: root.loadPowerActions(text())
  }

  component BookmarkIcon: Canvas {
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.lineWidth = 2.1;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      ctx.beginPath();
      ctx.arc(14, 14, 8.5, 0, Math.PI * 2, false);
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(5.5, 14);
      ctx.lineTo(22.5, 14);
      ctx.moveTo(14, 5.5);
      ctx.quadraticCurveTo(18.5, 14, 14, 22.5);
      ctx.moveTo(14, 5.5);
      ctx.quadraticCurveTo(9.5, 14, 14, 22.5);
      ctx.stroke();
    }
  }

  function normalizeBucket(raw) {
    const out = {};
    if (!raw || typeof raw !== "object") return out;
    const keys = Object.keys(raw);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const entry = raw[k];
      if (entry && typeof entry === "object") {
        const count = Number(entry.count) || 0;
        const lastUsed = Number(entry.lastUsed) || 0;
        if (count > 0) {
          out[k] = { count: count, lastUsed: lastUsed };
        }
      }
    }
    return out;
  }

  function cloneUsage(stats) {
    return {
      apps: root.normalizeBucket(stats && stats.apps),
      bookmarks: root.normalizeBucket(stats && stats.bookmarks),
      themes: root.normalizeBucket(stats && stats.themes),
      power: root.normalizeBucket(stats && stats.power)
    };
  }

  function refreshSortUsage() {
    root.sortNow = Date.now();
    root.sortUsage = root.cloneUsage(root.usageStats);
  }

  function entryFrecency(usageMap, key, now) {
    if (!key || !usageMap) return { score: 0, lastUsed: 0 };
    const entry = usageMap[key];
    if (!entry || entry.count <= 0) return { score: 0, lastUsed: 0 };
    const ageDays = Math.max(0, (now - entry.lastUsed) / 86400000);
    return {
      score: entry.count * (1 + Math.pow(0.5, ageDays / 7)),
      lastUsed: entry.lastUsed
    };
  }

  function saveUsage() {
    const payload = JSON.stringify(root.usageStats);
    const script =
      "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/launcher-usage.json.tmp\" && mv -f \"$1/launcher-usage.json.tmp\" \"$1/launcher-usage.json\"";
    Quickshell.execDetached(["sh", "-c", script, "qs-usage", Theme.stateDir, payload]);
  }

  function recordUsage(bucket, key) {
    if (!key) return;
    const next = root.cloneUsage(root.usageStats);
    if (!next[bucket]) next[bucket] = {};
    const prev = next[bucket][key];
    next[bucket][key] = {
      count: (prev ? prev.count : 0) + 1,
      lastUsed: Date.now()
    };
    root.usageStats = next;
    root.saveUsage();
  }

  function focusSearch() {
    Qt.callLater(() => searchInput.forceActiveFocus());
  }

  function resetSelections() {
    appList.currentIndex = 0;
    bookmarkList.currentIndex = 0;
    themeList.currentIndex = 0;
    powerList.currentIndex = 0;
    Qt.callLater(() => {
      if (root.activeTab === 0) {
        appList.positionViewAtBeginning();
      } else if (root.activeTab === 1) {
        bookmarkList.positionViewAtBeginning();
      } else if (root.activeTab === 2) {
        themeList.positionViewAtBeginning();
      } else if (root.activeTab === 3) {
        powerList.positionViewAtBeginning();
      }
    });
  }

  function extractHost(url) {
    if (!url) return "";
    let host = String(url).trim().replace(/^[a-zA-Z0-9+.-]+:\/\//, "");
    host = host.replace(/[\/:?#].*$/, "").toLowerCase();
    host = host.replace(/^www\./, "");
    return host;
  }

  function expandCommand(cmd) {
    const home = Quickshell.env("HOME") || "";
    const out = [];
    for (let i = 0; i < cmd.length; i++) {
      const arg = String(cmd[i]);
      if (home.length > 0 && arg.startsWith("~/")) {
        out.push(home + arg.slice(1));
      } else {
        out.push(arg);
      }
    }
    return out;
  }

  function extractCommandUrl(command) {
    if (!Array.isArray(command)) return "";
    for (let i = 0; i < command.length; i++) {
      const arg = String(command[i]).trim();
      if (arg.startsWith("http://") || arg.startsWith("https://")) {
        return arg;
      }
    }
    return "";
  }

  function resolveBookmarkIconSource(icon, cachedMap) {
    if (!icon) return "";
    const trimmed = String(icon).trim();
    if (trimmed.length === 0) return "";
    if (trimmed.startsWith("favicons/")) {
      const favId = trimmed.slice("favicons/".length);
      return (favId.length > 0 && cachedMap && cachedMap[favId])
        ? ("file://" + root.faviconCacheDir + "/" + favId)
        : "";
    }
    if (trimmed.startsWith("file://")) return trimmed;
    if (trimmed.startsWith("~/")) {
      return "file://" + (Quickshell.env("HOME") || "") + trimmed.slice(1);
    }
    if (trimmed.startsWith("/")) return "file://" + trimmed;
    if (trimmed.startsWith("icons/")) return "file://" + root.configDir + "/" + trimmed;
    return "file://" + Theme.stateDir + "/" + trimmed;
  }

  function parseBookmarkEntry(entry) {
    if (!entry || typeof entry !== "object") return null;
    const id = typeof entry.id === "string" ? entry.id.trim() : "";
    const name = typeof entry.name === "string" ? entry.name.trim() : "";
    const icon = typeof entry.icon === "string" ? entry.icon.trim() : "";
    if (id.length === 0 || name.length === 0 || icon.length === 0) return null;
    if (!Array.isArray(entry.command) || entry.command.length === 0) return null;
    const command = [];
    for (let j = 0; j < entry.command.length; j++) {
      command.push(String(entry.command[j]));
    }
    const subtitle = typeof entry.subtitle === "string" ? entry.subtitle.trim() : "";
    const faviconId = icon.startsWith("favicons/") ? icon.slice("favicons/".length) : "";
    const fetchUrl = root.extractCommandUrl(command);
    return {
      id: id,
      name: name,
      subtitle: subtitle,
      icon: icon,
      command: command,
      faviconId: faviconId,
      fetchUrl: fetchUrl
    };
  }

  function loadBookmarks(rawText) {
    try {
      const parsed = JSON.parse(rawText);
      if (!Array.isArray(parsed)) return false;
      const list = [];
      for (let i = 0; i < parsed.length; i++) {
        const item = root.parseBookmarkEntry(parsed[i]);
        if (item) list.push(item);
      }
      root.bookmarks = list;
      root.syncFavicons();
      return true;
    } catch (e) {
      return false;
    }
  }

  function maybeApplySeedBookmarks() {
    if (!root.stateBookmarksChecked || root.stateBookmarksLoaded || !root.seedBookmarksLoaded) return;
    if (root.loadBookmarks(root.seedBookmarksRaw)) {
      root.stateBookmarksLoaded = true;
      root.saveBookmarks();
    }
  }

  function saveBookmarks() {
    const serialized = [];
    for (let i = 0; i < root.bookmarks.length; i++) {
      const b = root.bookmarks[i];
      serialized.push({
        id: b.id,
        name: b.name,
        subtitle: b.subtitle || "",
        icon: b.icon,
        command: b.command
      });
    }
    const payload = JSON.stringify(serialized, null, 2);
    const script =
      "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/bookmarks.json.tmp\" && mv -f \"$1/bookmarks.json.tmp\" \"$1/bookmarks.json\"";
    Quickshell.execDetached(["sh", "-c", script, "qs-bookmarks", Theme.stateDir, payload]);
  }

  function uniqueBookmarkId(base) {
    let slug = String(base || "").toLowerCase().replace(/[^a-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "");
    if (slug.length === 0) slug = "bookmark";
    const used = {};
    for (let i = 0; i < root.bookmarks.length; i++) {
      used[root.bookmarks[i].id] = true;
    }
    if (!used[slug]) return slug;
    let n = 2;
    while (used[slug + "-" + n]) n++;
    return slug + "-" + n;
  }

  function submitNewBookmark() {
    if (root.addingBookmark) return;
    let rawUrl = (bookmarkUrlInput.text || "").trim();
    if (rawUrl.length === 0) {
      root.addBookmarkStatus = "Enter a URL";
      bookmarkUrlInput.forceActiveFocus();
      return;
    }
    if (!/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(rawUrl)) {
      rawUrl = "https://" + rawUrl;
    }
    const host = root.extractHost(rawUrl);
    if (host.length === 0) {
      root.addBookmarkStatus = "Invalid URL";
      bookmarkUrlInput.forceActiveFocus();
      return;
    }
    const rawName = (bookmarkNameInput.text || "").trim();
    const name = rawName.length > 0 ? rawName : host;
    const id = root.uniqueBookmarkId(rawName.length > 0 ? rawName : host);
    const entry = root.parseBookmarkEntry({
      id: id,
      name: name,
      subtitle: host,
      icon: "favicons/" + id,
      command: [
        "sh",
        "~/.config/quickshell/open-bookmark.sh",
        rawUrl,
        host
      ]
    });
    if (!entry) return;

    root.pendingBookmark = entry;
    root.addingBookmark = true;
    root.addBookmarkStatus = "Fetching icon...";
    addBookmarkProc.exec(["sh", root.faviconFetcher, root.faviconCacheDir, entry.faviconId, rawUrl]);
  }

  function finishAddBookmark(output) {
    root.mergeCachedFavicons(output);
    if (root.pendingBookmark) {
      const next = root.bookmarks.slice();
      next.push(root.pendingBookmark);
      root.bookmarks = next;
      root.saveBookmarks();
      bookmarkNameInput.text = "";
      bookmarkUrlInput.text = "";
      root.addBookmarkStatus = "";
      root.pendingBookmark = null;
      root.addingBookmark = false;
      root.focusSearch();
    } else {
      root.addingBookmark = false;
    }
  }

  function resolveConfigIcon(icon) {
    if (!icon) return "";
    const trimmed = String(icon).trim();
    if (trimmed.length === 0) return "";
    if (trimmed.startsWith("file://")) return trimmed;
    if (trimmed.startsWith("/")) return "file://" + trimmed;
    return "file://" + root.configDir + "/" + trimmed;
  }

  function loadPowerActions(rawText) {
    try {
      const parsed = JSON.parse(rawText);
      if (!Array.isArray(parsed)) return;
      const list = [];
      for (let i = 0; i < parsed.length; i++) {
        const entry = parsed[i];
        if (!entry || typeof entry !== "object") continue;
        const name = typeof entry.name === "string" ? entry.name.trim() : "";
        if (name.length === 0) continue;
        const rawId = (typeof entry.id === "string" && entry.id.trim().length > 0)
          ? entry.id.trim()
          : name.toLowerCase().replace(/[^a-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "");
        if (!rawId) continue;
        const subtitle = typeof entry.subtitle === "string" ? entry.subtitle.trim() : "";
        const iconSource = root.resolveConfigIcon(entry.icon);
        const command = [];
        if (Array.isArray(entry.command)) {
          for (let j = 0; j < entry.command.length; j++) {
            command.push(String(entry.command[j]));
          }
        }
        if (command.length === 0) continue;
        list.push({
          id: rawId,
          name: name,
          subtitle: subtitle,
          iconSource: iconSource,
          command: command
        });
      }
      root.powerActions = list;
    } catch (e) {
      // Ignore malformed power-actions file
    }
  }

  function mergeCachedFavicons(output) {
    const next = {};
    const existingKeys = Object.keys(root.cachedFavicons || {});
    for (let i = 0; i < existingKeys.length; i++) {
      next[existingKeys[i]] = root.cachedFavicons[existingKeys[i]];
    }
    const lines = (output || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
      const id = lines[i].trim();
      if (id.length > 0) {
        next[id] = true;
      }
    }
    root.cachedFavicons = next;
  }

  function hasMissingFavicons() {
    for (let i = 0; i < root.bookmarks.length; i++) {
      const b = root.bookmarks[i];
      if (b && b.faviconId && b.fetchUrl && !root.cachedFavicons[b.faviconId]) {
        return true;
      }
    }
    return false;
  }

  function syncFavicons() {
    if (faviconSyncProc.running) return;
    const cmd = ["sh", root.faviconFetcher, root.faviconCacheDir];
    for (let i = 0; i < root.bookmarks.length; i++) {
      const b = root.bookmarks[i];
      if (b && b.faviconId) {
        cmd.push(b.faviconId);
        cmd.push(b.fetchUrl || "");
      }
    }
    if (cmd.length > 3) {
      faviconSyncProc.exec(cmd);
    }
  }

  function switchTab(tab) {
    root.activeTab = ((tab % root.tabCount) + root.tabCount) % root.tabCount;
    root.addBookmarkStatus = "";
    if (root.activeTab === 1 && root.hasMissingFavicons()) {
      root.syncFavicons();
    }
    root.query = "";
    searchInput.text = "";
    root.refreshSortUsage();
    root.resetSelections();
    if (root.shown) {
      root.focusSearch();
    }
  }

  function cycleTab(delta) {
    root.switchTab(root.activeTab + delta);
  }

  function show(tab) {
    const targetTab = (tab >= 0 && tab < root.tabCount) ? tab : 0;
    const focused = Hyprland.focusedMonitor;
    if (focused) {
      const screens = Quickshell.screens;
      for (let i = 0; i < screens.length; i++) {
        if (screens[i].name === focused.name) {
          root.screen = screens[i];
          break;
        }
      }
    }
    root.query = "";
    searchInput.text = "";
    root.addBookmarkStatus = "";
    root.activeTab = targetTab;
    if (root.activeTab === 1 && root.hasMissingFavicons()) {
      root.syncFavicons();
    }
    root.refreshSortUsage();
    root.shown = true;
    root.resetSelections();
    root.focusSearch();
  }

  function hide() {
    root.shown = false;
  }

  function toggleTab(tab) {
    const targetTab = (tab >= 0 && tab < root.tabCount) ? tab : 0;
    if (root.shown && root.activeTab === targetTab) {
      root.hide();
    } else if (root.shown) {
      root.switchTab(targetTab);
    } else {
      root.show(targetTab);
    }
  }

  function toggle() {
    root.toggleTab(0);
  }

  function toggleBookmarks() {
    root.toggleTab(1);
  }

  function toggleThemes() {
    root.toggleTab(2);
  }

  function togglePower() {
    root.toggleTab(3);
  }

  function moveSelection(delta) {
    let list = appList;
    let count = root.filteredApps.length;
    if (root.activeTab === 1) {
      list = bookmarkList;
      count = root.filteredBookmarks.length;
    } else if (root.activeTab === 2) {
      list = themeList;
      count = root.filteredThemes.length;
    } else if (root.activeTab === 3) {
      list = powerList;
      count = root.filteredPowerActions.length;
    }
    if (count === 0) return;
    let next = list.currentIndex + delta;
    if (next < 0) next = count - 1;
    if (next >= count) next = 0;
    list.currentIndex = next;
    list.positionViewAtIndex(next, ListView.Contain);
  }

  function activateSelected() {
    if (root.activeTab === 0) {
      root.launchSelected();
    } else if (root.activeTab === 1) {
      root.openSelectedBookmark();
    } else if (root.activeTab === 2) {
      root.applySelectedTheme();
    } else if (root.activeTab === 3) {
      root.runSelectedPower();
    }
  }

  function openBookmark(entry) {
    if (!entry || !Array.isArray(entry.command) || entry.command.length === 0) return;
    root.recordUsage("bookmarks", entry.id || entry.name);
    root.hide();
    Quickshell.execDetached(root.expandCommand(entry.command));
  }

  function openSelectedBookmark() {
    const items = root.filteredBookmarks;
    if (items.length === 0) return;
    const idx = Math.max(0, Math.min(bookmarkList.currentIndex, items.length - 1));
    root.openBookmark(items[idx]);
  }

  function selectTheme(themeId) {
    if (!themeId) return;
    root.recordUsage("themes", themeId);
    Theme.setTheme(themeId);
  }

  function applySelectedTheme() {
    const themes = root.filteredThemes;
    if (themes.length === 0) return;
    const idx = Math.max(0, Math.min(themeList.currentIndex, themes.length - 1));
    root.selectTheme(themes[idx].id);
  }

  function runPowerAction(entry) {
    if (!entry || !Array.isArray(entry.command) || entry.command.length === 0) return;
    root.recordUsage("power", entry.id || entry.name);
    root.hide();
    Quickshell.execDetached(root.expandCommand(entry.command));
  }

  function runSelectedPower() {
    const actions = root.filteredPowerActions;
    if (actions.length === 0) return;
    const idx = Math.max(0, Math.min(powerList.currentIndex, actions.length - 1));
    root.runPowerAction(actions[idx]);
  }

  function launch(entry) {
    if (!entry) return;
    root.recordUsage("apps", entry.id || entry.name || "");
    root.hide();
    if (entry.runInTerminal && entry.command && entry.command.length > 0) {
      const args = ["kitty", "-e"];
      for (let i = 0; i < entry.command.length; i++) {
        args.push(entry.command[i]);
      }
      if (entry.workingDirectory && entry.workingDirectory.length > 0) {
        Quickshell.execDetached({
          command: args,
          workingDirectory: entry.workingDirectory
        });
      } else {
        Quickshell.execDetached(args);
      }
    } else {
      entry.execute();
    }
  }

  function launchSelected() {
    const apps = root.filteredApps;
    if (apps.length === 0) return;
    const idx = Math.max(0, Math.min(appList.currentIndex, apps.length - 1));
    root.launch(apps[idx]);
  }

  readonly property var filteredApps: {
    const q = root.query.trim().toLowerCase();
    const all = DesktopEntries.applications.values;
    const usageMap = root.sortUsage.apps;
    const now = root.sortNow;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const app = all[i];
      if (!app || app.noDisplay) continue;

      const name = (app.name || "").toLowerCase();
      const genericName = (app.genericName || "").toLowerCase();
      const comment = (app.comment || "").toLowerCase();
      const id = (app.id || "").toLowerCase();
      const usageKey = app.id || app.name || "";
      const freq = root.entryFrecency(usageMap, usageKey, now);

      if (q.length === 0) {
        scored.push({
          app: app,
          rank: 0,
          score: freq.score,
          lastUsed: freq.lastUsed,
          name: name
        });
        continue;
      }

      let rank = -1;
      if (name.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1) {
        rank = 1;
      } else if (genericName.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 2;
      } else if (comment.indexOf(q) !== -1) {
        rank = 3;
      } else if (app.keywords) {
        for (let k = 0; k < app.keywords.length; k++) {
          if (app.keywords[k].toLowerCase().indexOf(q) !== -1) {
            rank = 3;
            break;
          }
        }
      }

      if (rank !== -1) {
        scored.push({
          app: app,
          rank: rank,
          score: freq.score,
          lastUsed: freq.lastUsed,
          name: name
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      return a.name.localeCompare(b.name);
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].app);
    }
    return result;
  }

  readonly property var filteredBookmarks: {
    const q = root.query.trim().toLowerCase();
    const all = root.bookmarks;
    const usageMap = root.sortUsage.bookmarks;
    const now = root.sortNow;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const bookmark = all[i];
      const name = (bookmark.name || "").toLowerCase();
      const id = (bookmark.id || "").toLowerCase();
      const subtitle = (bookmark.subtitle || "").toLowerCase();
      const commandText = Array.isArray(bookmark.command) ? bookmark.command.join(" ").toLowerCase() : "";
      const freq = root.entryFrecency(usageMap, bookmark.id || bookmark.name, now);

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q) || id.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 1;
      } else if (subtitle.indexOf(q) !== -1 || commandText.indexOf(q) !== -1) {
        rank = 2;
      }

      if (rank !== -1) {
        scored.push({
          bookmark: bookmark,
          rank: rank,
          score: freq.score,
          lastUsed: freq.lastUsed,
          order: i
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      return a.order - b.order;
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].bookmark);
    }
    return result;
  }

  readonly property var filteredThemes: {
    const q = root.query.trim().toLowerCase();
    const all = Theme.themes;
    const usageMap = root.sortUsage.themes;
    const now = root.sortNow;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const theme = all[i];
      const name = (theme.name || "").toLowerCase();
      const id = (theme.id || "").toLowerCase();
      const tagline = (theme.tagline || "").toLowerCase();
      const freq = root.entryFrecency(usageMap, theme.id, now);

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q) || id.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 1;
      } else if (tagline.indexOf(q) !== -1) {
        rank = 2;
      }

      if (rank !== -1) {
        scored.push({
          theme: theme,
          rank: rank,
          score: freq.score,
          lastUsed: freq.lastUsed,
          order: i
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      return a.order - b.order;
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].theme);
    }
    return result;
  }

  readonly property var filteredPowerActions: {
    const q = root.query.trim().toLowerCase();
    const all = root.powerActions;
    const usageMap = root.sortUsage.power;
    const now = root.sortNow;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const action = all[i];
      const name = (action.name || "").toLowerCase();
      const id = (action.id || "").toLowerCase();
      const subtitle = (action.subtitle || "").toLowerCase();
      const freq = root.entryFrecency(usageMap, action.id, now);

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q) || id.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 1;
      } else if (subtitle.indexOf(q) !== -1) {
        rank = 2;
      }

      if (rank !== -1) {
        scored.push({
          action: action,
          rank: rank,
          score: freq.score,
          lastUsed: freq.lastUsed,
          order: i
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      return a.order - b.order;
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].action);
    }
    return result;
  }

  onFilteredAppsChanged: {
    if (!appList) return;
    appList.currentIndex = 0;
    appList.positionViewAtBeginning();
  }

  onFilteredBookmarksChanged: {
    if (!bookmarkList) return;
    bookmarkList.currentIndex = 0;
    bookmarkList.positionViewAtBeginning();
  }

  onFilteredThemesChanged: {
    if (!themeList) return;
    themeList.currentIndex = 0;
    themeList.positionViewAtBeginning();
  }

  onFilteredPowerActionsChanged: {
    if (!powerList) return;
    powerList.currentIndex = 0;
    powerList.positionViewAtBeginning();
  }

  visible: root.shown
  color: Theme.scrim
  exclusionMode: ExclusionMode.Ignore

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  WlrLayershell.namespace: "quickshell-launcher"

  MouseArea {
    anchors.fill: parent
    onClicked: root.hide()
  }

  Rectangle {
    id: card
    anchors.centerIn: parent
    width: Math.min(540, parent.width - 40)
    height: Math.min(490, parent.height - 80)
    radius: Theme.radiusLarge
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.border

    Keys.onEscapePressed: root.hide()

    // Swallow clicks inside the card so they don't hit the backdrop MouseArea
    MouseArea {
      anchors.fill: parent
      onClicked: searchInput.forceActiveFocus()
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: 12
      spacing: 10

      // Tab bar
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
          Layout.preferredHeight: 44
          Layout.preferredWidth: tabRow.implicitWidth + 8
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: Theme.border

          Row {
            id: tabRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
              model: [
                { label: "Apps", shortcut: "Super+Space", tabIndex: 0 },
                { label: "Bookmarks", shortcut: "Super+B", tabIndex: 1 },
                { label: "Themes", shortcut: "Super+T", tabIndex: 2 },
                { label: "Power", shortcut: "Super+P", tabIndex: 3 }
              ]

              delegate: Rectangle {
                id: tabPill
                required property var modelData
                readonly property bool isCurrent: root.activeTab === modelData.tabIndex

                width: Math.max(70, tabContent.implicitWidth + 18)
                height: 36
                radius: Math.max(0, Theme.radius - 2)
                color: {
                  if (isCurrent) return modelData.tabIndex === 3 ? Theme.danger : Theme.accent;
                  if (tabMouse.containsMouse) return Theme.surfaceHover;
                  return "transparent";
                }

                Behavior on color {
                  ColorAnimation {
                    duration: 120
                  }
                }

                Column {
                  id: tabContent
                  anchors.centerIn: parent
                  spacing: 1

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tabPill.modelData.label
                    color: tabPill.isCurrent ? Theme.accentText : Theme.textMuted
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: tabPill.isCurrent ? Font.DemiBold : Font.Medium
                  }

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tabPill.modelData.shortcut
                    color: tabPill.isCurrent ? Theme.accentText : Theme.textDim
                    opacity: tabPill.isCurrent ? 0.75 : 1.0
                    font.pixelSize: Theme.fontSizeSmall - 2
                  }
                }

                MouseArea {
                  id: tabMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.switchTab(tabPill.modelData.tabIndex)
                }
              }
            }
          }
        }

        Item {
          Layout.fillWidth: true
        }

        Text {
          text: "Tab to switch"
          color: Theme.textDim
          font.pixelSize: Theme.fontSizeSmall - 1
        }
      }

      // Shared search bar
      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: Theme.radius
        color: Theme.surface
        border.width: 1
        border.color: searchInput.activeFocus ? root.tabAccent : Theme.border

        Behavior on border.color {
          ColorAnimation {
            duration: 120
          }
        }

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: 12
          anchors.rightMargin: 12
          spacing: 8

          Text {
            text: ">"
            color: root.tabAccent
            font.pixelSize: Theme.fontSize + 1
            font.bold: true
          }

          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.searchPlaceholder
              color: Theme.textDim
              font.pixelSize: Theme.fontSize
              visible: searchInput.text.length === 0
            }

            TextInput {
              id: searchInput
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              color: Theme.text
              selectionColor: root.tabAccent
              selectedTextColor: Theme.accentText
              font.pixelSize: Theme.fontSize
              clip: true

              onTextChanged: root.query = text

              Keys.onEscapePressed: root.hide()
              Keys.onDownPressed: root.moveSelection(1)
              Keys.onUpPressed: root.moveSelection(-1)
              Keys.onTabPressed: root.cycleTab(1)
              Keys.onBacktabPressed: root.cycleTab(-1)
              Keys.onReturnPressed: root.activateSelected()
              Keys.onEnterPressed: root.activateSelected()
              Keys.onPressed: event => {
                if ((event.modifiers & Qt.ControlModifier) !== 0) {
                  if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
                    root.moveSelection(1);
                    event.accepted = true;
                  } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
                    root.moveSelection(-1);
                    event.accepted = true;
                  }
                }
              }
            }
          }

          Text {
            text: root.activeResultCount.toString()
            color: Theme.textDim
            font.pixelSize: Theme.fontSizeSmall
          }
        }
      }

      // Tab 0: Apps
      ListView {
        id: appList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 0
        clip: true
        spacing: 4
        currentIndex: 0
        highlightFollowsCurrentItem: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.filteredApps

        delegate: Rectangle {
          id: appRow
          required property var modelData
          required property int index

          readonly property bool selected: appList.currentIndex === index
          readonly property string iconSource: modelData.icon
            ? Quickshell.iconPath(modelData.icon, true)
            : ""
          readonly property string subtitle: modelData.genericName || modelData.comment || ""

          width: appList.width
          height: 44
          radius: Theme.radius
          color: {
            if (selected) return Theme.surfaceHover;
            if (rowMouse.containsMouse) return Theme.surface;
            return "transparent";
          }

          Rectangle {
            visible: appRow.selected
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 22
            radius: Math.min(2, Theme.radius)
            color: Theme.accent
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            Rectangle {
              Layout.preferredWidth: 26
              Layout.preferredHeight: 26
              Layout.alignment: Qt.AlignVCenter
              radius: Theme.radius
              color: appRow.iconSource.length > 0 ? "transparent" : Theme.surface

              IconImage {
                anchors.fill: parent
                visible: appRow.iconSource.length > 0
                source: appRow.iconSource
                mipmap: true
              }

              Text {
                anchors.centerIn: parent
                visible: appRow.iconSource.length === 0
                text: (appRow.modelData.name || "?").charAt(0).toUpperCase()
                color: Theme.accent
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 1

              Text {
                Layout.fillWidth: true
                text: appRow.modelData.name || appRow.modelData.id
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: appRow.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              Text {
                Layout.fillWidth: true
                visible: appRow.subtitle.length > 0
                text: appRow.subtitle
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
                maximumLineCount: 1
              }
            }
          }

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.launch(appRow.modelData)
          }
        }

        Text {
          anchors.centerIn: parent
          visible: appList.count === 0
          text: "No matching apps"
          color: Theme.textMuted
          font.pixelSize: Theme.fontSize
        }
      }

      // Tab 1: Bookmarks
      ColumnLayout {
        id: bookmarksTab
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 1
        spacing: 8

        ListView {
          id: bookmarkList
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          spacing: 6
          currentIndex: 0
          highlightFollowsCurrentItem: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.filteredBookmarks

          delegate: Rectangle {
            id: bookmarkRow
            required property var modelData
            required property int index

            readonly property bool selected: bookmarkList.currentIndex === index

            width: bookmarkList.width
            height: 54
            radius: Theme.radius
            color: {
              if (selected) return Theme.surfaceHover;
              if (bookmarkMouse.containsMouse) return Theme.surface;
              return "transparent";
            }

            Behavior on color {
              ColorAnimation {
                duration: 120
              }
            }

            Rectangle {
              visible: bookmarkRow.selected
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: 3
              height: 26
              radius: Math.min(2, Theme.radius)
              color: Theme.accent
            }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 14
              anchors.rightMargin: 12
              spacing: 12

              Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radius
                color: bookmarkRow.selected ? Theme.bg : Theme.surface

                Image {
                  id: bookmarkFavicon
                  anchors.centerIn: parent
                  width: 20
                  height: 20
                  sourceSize.width: 40
                  sourceSize.height: 40
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  mipmap: true
                  asynchronous: true
                  cache: true
                  source: root.resolveBookmarkIconSource(bookmarkRow.modelData.icon, root.cachedFavicons)
                  visible: status === Image.Ready
                }

                BookmarkIcon {
                  anchors.centerIn: parent
                  width: 20
                  height: 20
                  visible: bookmarkFavicon.status !== Image.Ready
                  strokeColor: (bookmarkRow.selected || bookmarkMouse.containsMouse) ? Theme.accent : Theme.textMuted
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                  Layout.fillWidth: true
                  text: bookmarkRow.modelData.name
                  color: Theme.text
                  font.pixelSize: Theme.fontSize
                  font.weight: bookmarkRow.selected ? Font.DemiBold : Font.Normal
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }

                Text {
                  Layout.fillWidth: true
                  text: bookmarkRow.modelData.subtitle
                  color: Theme.textMuted
                  font.pixelSize: Theme.fontSizeSmall - 1
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }
              }
            }

            MouseArea {
              id: bookmarkMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openBookmark(bookmarkRow.modelData)
            }
          }

          Text {
            anchors.centerIn: parent
            visible: bookmarkList.count === 0
            text: "No matching bookmarks"
            color: Theme.textMuted
            font.pixelSize: Theme.fontSize
          }
        }

        // Always-visible Add bookmark bar
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 64
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: (bookmarkNameInput.activeFocus || bookmarkUrlInput.activeFocus) ? Theme.accent : Theme.border

          Behavior on border.color {
            ColorAnimation {
              duration: 120
            }
          }

          // Swallow clicks so clicking the form doesn't bounce focus back to searchInput
          MouseArea {
            anchors.fill: parent
          }

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            RowLayout {
              Layout.fillWidth: true

              Text {
                text: "Add bookmark"
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: Font.Medium
              }

              Item {
                Layout.fillWidth: true
              }

              Text {
                text: root.addBookmarkStatus.length > 0 ? root.addBookmarkStatus : "Enter to save"
                color: root.addBookmarkStatus.length > 0 ? Theme.accent : Theme.textDim
                font.pixelSize: Theme.fontSizeSmall - 2
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 6

              Rectangle {
                Layout.preferredWidth: 130
                Layout.preferredHeight: 30
                radius: Math.max(0, Theme.radius - 2)
                color: Theme.bg
                border.width: 1
                border.color: bookmarkNameInput.activeFocus ? Theme.accent : Theme.border

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.IBeamCursor
                  onClicked: bookmarkNameInput.forceActiveFocus()
                }

                Text {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  text: "Name"
                  color: Theme.textDim
                  font.pixelSize: Theme.fontSizeSmall
                  visible: bookmarkNameInput.text.length === 0
                }

                TextInput {
                  id: bookmarkNameInput
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  enabled: !root.addingBookmark
                  color: Theme.text
                  selectionColor: Theme.accent
                  selectedTextColor: Theme.accentText
                  font.pixelSize: Theme.fontSizeSmall
                  clip: true

                  onTextChanged: root.addBookmarkStatus = ""
                  Keys.onEscapePressed: root.hide()
                  Keys.onTabPressed: bookmarkUrlInput.forceActiveFocus()
                  Keys.onBacktabPressed: searchInput.forceActiveFocus()
                  Keys.onReturnPressed: {
                    if (bookmarkUrlInput.text.trim().length > 0) {
                      root.submitNewBookmark();
                    } else {
                      bookmarkUrlInput.forceActiveFocus();
                    }
                  }
                  Keys.onEnterPressed: {
                    if (bookmarkUrlInput.text.trim().length > 0) {
                      root.submitNewBookmark();
                    } else {
                      bookmarkUrlInput.forceActiveFocus();
                    }
                  }
                }
              }

              Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: Math.max(0, Theme.radius - 2)
                color: Theme.bg
                border.width: 1
                border.color: bookmarkUrlInput.activeFocus ? Theme.accent : Theme.border

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.IBeamCursor
                  onClicked: bookmarkUrlInput.forceActiveFocus()
                }

                Text {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  text: "https://example.com"
                  color: Theme.textDim
                  font.pixelSize: Theme.fontSizeSmall
                  visible: bookmarkUrlInput.text.length === 0
                }

                TextInput {
                  id: bookmarkUrlInput
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  enabled: !root.addingBookmark
                  color: Theme.text
                  selectionColor: Theme.accent
                  selectedTextColor: Theme.accentText
                  font.pixelSize: Theme.fontSizeSmall
                  clip: true

                  onTextChanged: root.addBookmarkStatus = ""
                  Keys.onEscapePressed: root.hide()
                  Keys.onTabPressed: searchInput.forceActiveFocus()
                  Keys.onBacktabPressed: bookmarkNameInput.forceActiveFocus()
                  Keys.onReturnPressed: root.submitNewBookmark()
                  Keys.onEnterPressed: root.submitNewBookmark()
                }
              }

              Rectangle {
                readonly property bool canAdd: !root.addingBookmark && bookmarkUrlInput.text.trim().length > 0

                Layout.preferredWidth: 62
                Layout.preferredHeight: 30
                radius: Math.max(0, Theme.radius - 2)
                color: canAdd ? Theme.accent : Theme.surfaceHover
                opacity: canAdd ? (addBtnMouse.containsMouse ? 0.9 : 1.0) : 0.7

                Text {
                  anchors.centerIn: parent
                  text: root.addingBookmark ? "..." : "+ Add"
                  color: parent.canAdd ? Theme.accentText : Theme.textDim
                  font.pixelSize: Theme.fontSizeSmall - 1
                  font.weight: Font.DemiBold
                }

                MouseArea {
                  id: addBtnMouse
                  anchors.fill: parent
                  enabled: parent.canAdd
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.submitNewBookmark()
                }
              }
            }
          }
        }
      }

      // Tab 2: Themes
      ListView {
        id: themeList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 2
        clip: true
        spacing: 6
        currentIndex: 0
        highlightFollowsCurrentItem: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.filteredThemes

        delegate: Rectangle {
          id: themeRow
          required property var modelData
          required property int index

          readonly property bool isActive: Theme.currentId === modelData.id
          readonly property bool selected: themeList.currentIndex === index

          width: themeList.width
          height: 54
          radius: Theme.radius
          color: {
            if (selected) return Theme.surfaceHover;
            if (themeMouse.containsMouse || isActive) return Theme.surface;
            return "transparent";
          }
          border.width: isActive ? 1 : 0
          border.color: Theme.accent

          Behavior on color {
            ColorAnimation {
              duration: 120
            }
          }

          Rectangle {
            visible: themeRow.selected || themeRow.isActive
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 26
            radius: Math.min(2, Theme.radius)
            color: themeRow.modelData.accent
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 12

            // Mini palette preview card
            Rectangle {
              Layout.preferredWidth: 74
              Layout.preferredHeight: 34
              Layout.alignment: Qt.AlignVCenter
              radius: Math.min(6, themeRow.modelData.radius)
              color: themeRow.modelData.kittyBg
              border.width: 1
              border.color: themeRow.modelData.border

              Row {
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                  model: [
                    themeRow.modelData.surface,
                    themeRow.modelData.accent,
                    themeRow.modelData.success,
                    themeRow.modelData.warning,
                    themeRow.modelData.danger
                  ]

                  delegate: Rectangle {
                    required property color modelData
                    width: 10
                    height: 18
                    radius: Math.min(3, themeRow.modelData.radius)
                    color: modelData
                  }
                }
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 2

              Text {
                Layout.fillWidth: true
                text: themeRow.modelData.name
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: (themeRow.isActive || themeRow.selected) ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              Text {
                Layout.fillWidth: true
                text: themeRow.modelData.tagline
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
                maximumLineCount: 1
              }
            }

            Rectangle {
              visible: themeRow.isActive
              Layout.preferredWidth: activeLabel.implicitWidth + 14
              Layout.preferredHeight: 22
              Layout.alignment: Qt.AlignVCenter
              radius: Math.max(0, Theme.radius - 2)
              color: Theme.accent

              Text {
                id: activeLabel
                anchors.centerIn: parent
                text: "Active"
                color: Theme.accentText
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: Font.DemiBold
              }
            }
          }

          MouseArea {
            id: themeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              themeList.currentIndex = themeRow.index;
              root.selectTheme(themeRow.modelData.id);
              searchInput.forceActiveFocus();
            }
          }
        }

        Text {
          anchors.centerIn: parent
          visible: themeList.count === 0
          text: "No matching themes"
          color: Theme.textMuted
          font.pixelSize: Theme.fontSize
        }
      }

      // Tab 3: Power
      ListView {
        id: powerList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 3
        clip: true
        spacing: 6
        currentIndex: 0
        highlightFollowsCurrentItem: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.filteredPowerActions

        delegate: Rectangle {
          id: powerRow
          required property var modelData
          required property int index

          readonly property bool selected: powerList.currentIndex === index

          width: powerList.width
          height: 54
          radius: Theme.radius
          color: {
            if (selected) return Theme.surfaceHover;
            if (powerMouse.containsMouse) return Theme.surface;
            return "transparent";
          }

          Behavior on color {
            ColorAnimation {
              duration: 120
            }
          }

          Rectangle {
            visible: powerRow.selected
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 26
            radius: Math.min(2, Theme.radius)
            color: Theme.danger
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 12

            Rectangle {
              Layout.preferredWidth: 34
              Layout.preferredHeight: 34
              Layout.alignment: Qt.AlignVCenter
              radius: Theme.radius
              color: powerRow.selected ? Theme.bg : Theme.surface

              Image {
                id: powerIconImg
                anchors.centerIn: parent
                width: 20
                height: 20
                sourceSize.width: 40
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                visible: false
                source: powerRow.modelData.iconSource || ""
              }

              MultiEffect {
                anchors.fill: powerIconImg
                source: powerIconImg
                visible: powerIconImg.status === Image.Ready
                brightness: 1.0
                colorization: 1.0
                colorizationColor: (powerRow.selected || powerMouse.containsMouse) ? Theme.danger : Theme.textMuted
              }

              Text {
                anchors.centerIn: parent
                visible: powerIconImg.status !== Image.Ready
                text: (powerRow.modelData.name || "?").charAt(0).toUpperCase()
                color: (powerRow.selected || powerMouse.containsMouse) ? Theme.danger : Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 2

              Text {
                Layout.fillWidth: true
                text: powerRow.modelData.name
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: powerRow.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              Text {
                Layout.fillWidth: true
                text: powerRow.modelData.subtitle
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
                maximumLineCount: 1
              }
            }
          }

          MouseArea {
            id: powerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.runPowerAction(powerRow.modelData)
          }
        }

        Text {
          anchors.centerIn: parent
          visible: powerList.count === 0
          text: "No matching power actions"
          color: Theme.textMuted
          font.pixelSize: Theme.fontSize
        }
      }
    }
  }
}
