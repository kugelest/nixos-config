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
  property string activeTabId: "apps"
  property string query: ""
  property var usageStats: ({})
  property var sortUsage: ({})
  property real sortNow: Date.now()
  property point lastHoverPos: Qt.point(-1, -1)

  readonly property string tabLoaderScript: Theme.scriptsDir + "/load-tabs.sh"
  readonly property string faviconFetcher: Theme.scriptsDir + "/fetch-favicons.sh"
  readonly property string bookmarkFetcher: Theme.scriptsDir + "/fetch-bookmark.sh"
  readonly property string faviconCacheDir: Theme.stateDir + "/favicons"
  property var cachedFavicons: ({})
  property bool addingBookmark: false
  property var pendingBookmark: null
  property string pendingBookmarkTabId: ""
  property string addBookmarkStatus: ""

  readonly property var builtinTabs: [
    {
      id: "apps",
      kind: "apps",
      label: "Apps",
      shortcut: "Super+Space",
      placeholder: "Search apps...",
      accentKey: "accent",
      order: 0
    },
    {
      id: "themes",
      kind: "themes",
      label: "Themes",
      shortcut: "Super+T",
      placeholder: "Search themes...",
      accentKey: "accent",
      order: 20
    }
  ]

  property var tabs: builtinTabs

  readonly property var activeTabObj: {
    for (let i = 0; i < root.tabs.length; i++) {
      if (root.tabs[i].id === root.activeTabId) {
        return root.tabs[i];
      }
    }
    return root.tabs.length > 0 ? root.tabs[0] : null;
  }

  readonly property int activeTabIndex: {
    for (let i = 0; i < root.tabs.length; i++) {
      if (root.tabs[i].id === root.activeTabId) {
        return i;
      }
    }
    return 0;
  }

  readonly property string activeTabKind: root.activeTabObj ? root.activeTabObj.kind : "apps"
  readonly property color tabAccent: root.resolveAccentColor(root.activeTabObj ? root.activeTabObj.accentKey : "accent")
  readonly property string searchPlaceholder: root.activeTabObj ? root.activeTabObj.placeholder : "Search..."
  readonly property int activeResultCount: {
    if (root.activeTabKind === "themes") return root.filteredThemes.length;
    if (root.activeTabKind === "json") return root.filteredJsonItems.length;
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
    id: tabLoaderProc
    stdout: StdioCollector {
      onStreamFinished: root.loadDiscoveredTabs(text)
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

  Component.onCompleted: {
    tabLoaderProc.exec(["sh", root.tabLoaderScript, Theme.dataDir, Theme.stateDir]);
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

  function resolveAccentColor(accentKey) {
    if (accentKey === "danger") return Theme.danger;
    if (accentKey === "warning") return Theme.warning;
    if (accentKey === "success") return Theme.success;
    return Theme.accent;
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
    const out = {};
    if (!stats || typeof stats !== "object") return out;
    const keys = Object.keys(stats);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      out[k] = root.normalizeBucket(stats[k]);
    }
    return out;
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
    if (!bucket || !key) return;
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
    themeList.currentIndex = 0;
    jsonList.currentIndex = 0;
    Qt.callLater(() => {
      if (root.activeTabKind === "themes") {
        themeList.positionViewAtBeginning();
      } else if (root.activeTabKind === "json") {
        jsonList.positionViewAtBeginning();
      } else {
        appList.positionViewAtBeginning();
      }
    });
  }

  function expandHomePath(p) {
    const str = String(p || "");
    if (str.startsWith("$QS_DESKTOP_ROOT/")) {
      return Theme.configDir + str.slice("$QS_DESKTOP_ROOT".length);
    }
    if (str.startsWith("$QS_CONFIG_PATH/")) {
      return Theme.configDir + str.slice("$QS_CONFIG_PATH".length);
    }
    if (str.startsWith("~/.config/quickshell/")) {
      return Theme.configDir + str.slice("~/.config/quickshell".length);
    }
    const home = Quickshell.env("HOME") || "";
    if (home.length > 0 && str.startsWith("~/")) {
      return home + str.slice(1);
    }
    return str;
  }

  function expandCommand(cmd) {
    if (cmd.length >= 2 && String(cmd[0]) === "sh" && String(cmd[1]).endsWith("/open-bookmark.sh")) {
      const out = ["sh", Theme.scriptsDir + "/open-bookmark.sh"];
      for (let i = 2; i < cmd.length; i++) {
        out.push(root.expandHomePath(cmd[i]));
      }
      return out;
    }
    const out = [];
    for (let i = 0; i < cmd.length; i++) {
      out.push(root.expandHomePath(cmd[i]));
    }
    return out;
  }

  function normalizeIconPath(icon) {
    if (!icon) return "";
    const trimmed = String(icon).trim();
    if (trimmed.length === 0) return "";
    if (trimmed.startsWith("favicons/")) {
      return "~/.local/state/quickshell/" + trimmed;
    }
    if (trimmed.startsWith("icons/")) {
      return "$QS_DESKTOP_ROOT/" + trimmed;
    }
    return trimmed;
  }

  function extractFaviconId(icon) {
    const expanded = root.expandHomePath(icon);
    const prefix = root.faviconCacheDir + "/";
    if (expanded.startsWith(prefix)) {
      const rest = expanded.slice(prefix.length);
      if (rest.length > 0 && rest.indexOf("/") === -1) {
        return rest;
      }
    }
    return "";
  }

  function resolveUnifiedIconSource(icon, cachedMap) {
    if (!icon) return "";
    const trimmed = String(icon).trim();
    if (trimmed.length === 0) return "";
    if (trimmed.startsWith("file://")) return trimmed;
    const expanded = root.expandHomePath(trimmed);
    const favPrefix = root.faviconCacheDir + "/";
    if (expanded.startsWith(favPrefix)) {
      const favId = expanded.slice(favPrefix.length);
      return (favId.length > 0 && cachedMap && cachedMap[favId])
        ? ("file://" + expanded)
        : "";
    }
    if (expanded.startsWith("/")) return "file://" + expanded;
    return "";
  }

  function extractHost(url) {
    if (!url) return "";
    let host = String(url).trim().replace(/^[a-zA-Z0-9+.-]+:\/\//, "");
    host = host.replace(/[\/:?#].*$/, "").toLowerCase();
    host = host.replace(/^www\./, "");
    return host;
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

  function parseJsonItem(entry) {
    if (!entry || typeof entry !== "object") return null;
    const id = typeof entry.id === "string" ? entry.id.trim() : "";
    const name = typeof entry.name === "string" ? entry.name.trim() : "";
    const icon = root.normalizeIconPath(entry.icon);
    if (id.length === 0 || name.length === 0 || icon.length === 0) return null;
    if (!Array.isArray(entry.command) || entry.command.length === 0) return null;
    const command = [];
    for (let j = 0; j < entry.command.length; j++) {
      command.push(String(entry.command[j]));
    }
    const subtitle = typeof entry.subtitle === "string" ? entry.subtitle.trim() : "";
    const faviconId = root.extractFaviconId(icon);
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

  function parseJsonItemsList(rawItems) {
    const items = [];
    if (!Array.isArray(rawItems)) return items;
    for (let i = 0; i < rawItems.length; i++) {
      const item = root.parseJsonItem(rawItems[i]);
      if (item) items.push(item);
    }
    return items;
  }

  function saveWritableTab(tabId, items) {
    if (!tabId || !/^[a-zA-Z0-9._-]+$/.test(tabId)) return;
    const serialized = [];
    for (let i = 0; i < items.length; i++) {
      const b = items[i];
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
      "mkdir -p \"$1\" && printf '%s\\n' \"$3\" > \"$1/$2.json.tmp\" && mv -f \"$1/$2.json.tmp\" \"$1/$2.json\"";
    Quickshell.execDetached(["sh", "-c", script, "qs-tab-save", Theme.stateDir, tabId, payload]);
  }

  function loadDiscoveredTabs(rawOutput) {
    const dataFiles = {};
    const stateFiles = {};
    const lines = (rawOutput || "").split("\n");
    let currentMap = null;
    let currentName = "";
    let buffer = [];

    function flush() {
      if (currentMap && currentName.length > 0) {
        currentMap[currentName] = buffer.join("\n");
      }
      buffer = [];
    }

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (line.startsWith("__QS_DATA__:")) {
        flush();
        currentMap = dataFiles;
        currentName = line.slice("__QS_DATA__:".length).trim();
      } else if (line.startsWith("__QS_STATE__:")) {
        flush();
        currentMap = stateFiles;
        currentName = line.slice("__QS_STATE__:".length).trim();
      } else if (currentMap) {
        buffer.push(line);
      }
    }
    flush();

    const discovered = [];
    const dataNames = Object.keys(dataFiles);
    for (let i = 0; i < dataNames.length; i++) {
      const fileName = dataNames[i];
      let parsed = null;
      try {
        parsed = JSON.parse(dataFiles[fileName]);
      } catch (e) {
        continue;
      }
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) continue;
      const tabId = typeof parsed.id === "string" ? parsed.id.trim() : "";
      const label = typeof parsed.label === "string" ? parsed.label.trim() : "";
      if (tabId.length === 0 || label.length === 0 || !Array.isArray(parsed.items)) continue;

      const writable = Boolean(parsed.writable);
      let items = null;
      if (writable && stateFiles[tabId + ".json"] !== undefined) {
        try {
          const stateParsed = JSON.parse(stateFiles[tabId + ".json"]);
          if (Array.isArray(stateParsed)) {
            items = root.parseJsonItemsList(stateParsed);
          } else if (stateParsed && typeof stateParsed === "object" && Array.isArray(stateParsed.items)) {
            items = root.parseJsonItemsList(stateParsed.items);
          }
        } catch (e) {
          items = null;
        }
      }
      if (items === null) {
        items = root.parseJsonItemsList(parsed.items);
        if (writable) {
          root.saveWritableTab(tabId, items);
        }
      }

      const shortcut = typeof parsed.shortcut === "string" ? parsed.shortcut.trim() : "";
      const placeholder = (typeof parsed.placeholder === "string" && parsed.placeholder.trim().length > 0)
        ? parsed.placeholder.trim()
        : ("Search " + label.toLowerCase() + "...");
      const accentKey = (typeof parsed.accent === "string" && parsed.accent.trim().length > 0)
        ? parsed.accent.trim()
        : "accent";
      const order = typeof parsed.order === "number" ? parsed.order : 25;
      const tintIcons = Boolean(parsed.tintIcons);
      const addMode = typeof parsed.addMode === "string" ? parsed.addMode.trim() : "";

      discovered.push({
        id: tabId,
        kind: "json",
        label: label,
        shortcut: shortcut,
        placeholder: placeholder,
        accentKey: accentKey,
        order: order,
        tintIcons: tintIcons,
        writable: writable,
        addMode: addMode,
        items: items
      });
    }

    const merged = root.builtinTabs.slice();
    for (let i = 0; i < discovered.length; i++) {
      merged.push(discovered[i]);
    }
    merged.sort((a, b) => {
      if (a.order !== b.order) return a.order - b.order;
      return a.label.localeCompare(b.label);
    });

    root.tabs = merged;
    root.syncFavicons();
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

  function tabHasMissingFavicons(tabObj) {
    if (!tabObj || tabObj.kind !== "json" || !Array.isArray(tabObj.items)) return false;
    for (let i = 0; i < tabObj.items.length; i++) {
      const item = tabObj.items[i];
      if (item && item.faviconId && item.fetchUrl && !root.cachedFavicons[item.faviconId]) {
        return true;
      }
    }
    return false;
  }

  function syncFavicons() {
    if (faviconSyncProc.running) return;
    const cmd = ["sh", root.faviconFetcher, root.faviconCacheDir];
    const seen = {};
    for (let t = 0; t < root.tabs.length; t++) {
      const tabObj = root.tabs[t];
      if (!tabObj || tabObj.kind !== "json" || !Array.isArray(tabObj.items)) continue;
      for (let i = 0; i < tabObj.items.length; i++) {
        const item = tabObj.items[i];
        if (item && item.faviconId && !seen[item.faviconId]) {
          seen[item.faviconId] = true;
          cmd.push(item.faviconId);
          cmd.push(item.fetchUrl || "");
        }
      }
    }
    if (cmd.length > 3) {
      faviconSyncProc.exec(cmd);
    }
  }

  function uniqueItemId(items, base) {
    let slug = String(base || "").toLowerCase().replace(/[^a-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "");
    if (slug.length === 0) slug = "item";
    const used = {};
    for (let i = 0; i < items.length; i++) {
      used[items[i].id] = true;
    }
    if (!used[slug]) return slug;
    let n = 2;
    while (used[slug + "-" + n]) n++;
    return slug + "-" + n;
  }

  function decodeHtmlEntities(str) {
    if (!str) return "";
    let s = String(str)
      .replace(/&amp;/gi, "&")
      .replace(/&lt;/gi, "<")
      .replace(/&gt;/gi, ">")
      .replace(/&quot;/gi, "\"")
      .replace(/&#39;|&apos;/gi, "'")
      .replace(/&nbsp;/gi, " ")
      .replace(/&ndash;/gi, "–")
      .replace(/&mdash;/gi, "—")
      .replace(/&bull;/gi, "•")
      .replace(/&middot;/gi, "·");
    s = s.replace(/&#x([0-9a-f]+);/gi, (_, hex) => {
      const code = parseInt(hex, 16);
      return isNaN(code) ? "" : String.fromCharCode(code);
    });
    s = s.replace(/&#([0-9]+);/g, (_, dec) => {
      const code = parseInt(dec, 10);
      return isNaN(code) ? "" : String.fromCharCode(code);
    });
    return s.replace(/\s+/g, " ").trim();
  }

  function isGenericTitle(text) {
    const t = String(text || "").trim().toLowerCase();
    if (t.length === 0) return true;
    const generic = [
      "welcome",
      "home",
      "homepage",
      "index",
      "loading",
      "error",
      "just a moment",
      "attention required",
      "access denied",
      "forbidden",
      "403",
      "404",
      "not found",
      "verify you are human",
      "robot or human",
      "sign in",
      "log in",
      "login"
    ];
    for (let i = 0; i < generic.length; i++) {
      if (t === generic[i] || t.startsWith(generic[i] + "...") || t.startsWith(generic[i] + " -") || t.startsWith(generic[i] + " |")) {
        return true;
      }
    }
    return false;
  }

  function stripHostTld(host) {
    let base = String(host || "").trim().toLowerCase().replace(/^www\./, "");
    const multiTlds = [".co.uk", ".org.uk", ".gov.uk", ".ac.uk", ".com.au", ".net.au", ".org.au", ".co.jp", ".co.nz", ".com.br"];
    let stripped = false;
    for (let i = 0; i < multiTlds.length; i++) {
      if (base.endsWith(multiTlds[i]) && base.length > multiTlds[i].length) {
        base = base.slice(0, base.length - multiTlds[i].length);
        stripped = true;
        break;
      }
    }
    if (!stripped) {
      const lastDot = base.lastIndexOf(".");
      if (lastDot > 0) {
        base = base.slice(0, lastDot);
      }
    }
    return base;
  }

  function prettyNameFromHost(host) {
    const base = root.stripHostTld(host);
    const words = base.replace(/[._-]+/g, " ").trim().split(/\s+/);
    const out = [];
    for (let i = 0; i < words.length; i++) {
      const w = words[i];
      if (w.length > 0) {
        out.push(w.charAt(0).toUpperCase() + w.slice(1));
      }
    }
    return out.length > 0 ? out.join(" ") : String(host || "Bookmark");
  }

  function isHomepageUrl(url) {
    const rest = String(url || "").trim().replace(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//, "").split(/[?#]/)[0];
    const slashIdx = rest.indexOf("/");
    if (slashIdx === -1) return true;
    const path = rest.slice(slashIdx);
    return path.length === 0 || path === "/";
  }

  function pickBookmarkName(siteNameRaw, titleRaw, url, host) {
    const siteName = root.decodeHtmlEntities(siteNameRaw);
    const title = root.decodeHtmlEntities(titleRaw);
    const segments = title.length > 0 ? title.split(/\s+(?:\||·|•|—|–|-)\s+/) : [];
    let firstTitleSegment = "";
    for (let i = 0; i < segments.length; i++) {
      const seg = segments[i].trim();
      if (!root.isGenericTitle(seg)) {
        firstTitleSegment = seg;
        break;
      }
    }

    if (root.isHomepageUrl(url)) {
      if (!root.isGenericTitle(siteName) && siteName.length <= 40) return siteName;
      if (!root.isGenericTitle(firstTitleSegment) && firstTitleSegment.length <= 48) return firstTitleSegment;
      if (!root.isGenericTitle(title)) return title.length > 48 ? title.slice(0, 48).trim() : title;
    } else {
      if (!root.isGenericTitle(title) && title.length <= 48) return title;
      if (!root.isGenericTitle(firstTitleSegment)) {
        return firstTitleSegment.length > 48 ? firstTitleSegment.slice(0, 48).trim() : firstTitleSegment;
      }
      if (!root.isGenericTitle(siteName) && siteName.length <= 40) return siteName;
    }

    return root.prettyNameFromHost(host);
  }

  function submitNewBookmark() {
    if (root.addingBookmark) return;
    const tabObj = root.activeTabObj;
    if (!tabObj || tabObj.kind !== "json" || !tabObj.writable) return;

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
    const hostSlugBase = root.stripHostTld(host) || host;
    const id = root.uniqueItemId(tabObj.items || [], hostSlugBase);
    const entry = root.parseJsonItem({
      id: id,
      name: root.prettyNameFromHost(host),
      subtitle: host,
      icon: "~/.local/state/quickshell/favicons/" + id,
      command: [
        "qs-open-bookmark",
        rawUrl,
        host
      ]
    });
    if (!entry) return;

    root.pendingBookmark = entry;
    root.pendingBookmarkTabId = tabObj.id;
    root.addingBookmark = true;
    root.addBookmarkStatus = "Fetching...";
    addBookmarkProc.exec(["sh", root.bookmarkFetcher, root.faviconCacheDir, entry.faviconId, rawUrl]);
  }

  function finishAddBookmark(output) {
    let favId = "";
    let siteName = "";
    let title = "";
    const lines = (output || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].replace(/\r$/, "");
      if (line.startsWith("FAVICON:")) {
        favId = line.slice("FAVICON:".length).trim();
      } else if (line.startsWith("SITE_NAME:")) {
        siteName = line.slice("SITE_NAME:".length);
      } else if (line.startsWith("TITLE:")) {
        title = line.slice("TITLE:".length);
      }
    }
    if (favId.length > 0) {
      root.mergeCachedFavicons(favId);
    }

    if (root.pendingBookmark && root.pendingBookmarkTabId.length > 0) {
      const targetTabId = root.pendingBookmarkTabId;
      const finalized = Object.assign({}, root.pendingBookmark, {
        name: root.pickBookmarkName(siteName, title, root.pendingBookmark.fetchUrl, root.pendingBookmark.subtitle)
      });
      const nextTabs = [];
      for (let i = 0; i < root.tabs.length; i++) {
        const t = root.tabs[i];
        if (t.id === targetTabId && t.kind === "json") {
          const nextItems = t.items.slice();
          nextItems.push(finalized);
          root.saveWritableTab(targetTabId, nextItems);
          nextTabs.push(Object.assign({}, t, { items: nextItems }));
        } else {
          nextTabs.push(t);
        }
      }
      root.tabs = nextTabs;
      bookmarkUrlInput.text = "";
      root.addBookmarkStatus = "";
      root.pendingBookmark = null;
      root.pendingBookmarkTabId = "";
      root.addingBookmark = false;
      root.focusSearch();
    } else {
      root.pendingBookmark = null;
      root.pendingBookmarkTabId = "";
      root.addingBookmark = false;
    }
  }

  function switchTabById(tabId) {
    root.activeTabId = tabId;
    root.addBookmarkStatus = "";
    root.lastHoverPos = Qt.point(-1, -1);
    if (root.tabHasMissingFavicons(root.activeTabObj)) {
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

  function switchTab(index) {
    const count = root.tabs.length;
    if (count === 0) return;
    const wrapped = ((index % count) + count) % count;
    root.switchTabById(root.tabs[wrapped].id);
  }

  function cycleTab(delta) {
    root.switchTab(root.activeTabIndex + delta);
  }

  function showTab(tabId) {
    const targetId = (typeof tabId === "string" && tabId.length > 0) ? tabId : "apps";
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
    root.lastHoverPos = Qt.point(-1, -1);
    root.activeTabId = targetId;
    if (root.tabHasMissingFavicons(root.activeTabObj)) {
      root.syncFavicons();
    }
    root.refreshSortUsage();
    root.shown = true;
    root.resetSelections();
    root.focusSearch();
  }

  function show(tab) {
    if (typeof tab === "string") {
      root.showTab(tab);
      return;
    }
    const idx = (tab >= 0 && tab < root.tabs.length) ? tab : 0;
    root.showTab(root.tabs.length > 0 ? root.tabs[idx].id : "apps");
  }

  function hide() {
    root.shown = false;
  }

  function toggleTabById(tabId) {
    const targetId = (typeof tabId === "string" && tabId.length > 0) ? tabId : "apps";
    if (root.shown && root.activeTabId === targetId) {
      root.hide();
    } else if (root.shown) {
      root.switchTabById(targetId);
    } else {
      root.showTab(targetId);
    }
  }

  function toggleTab(tab) {
    if (typeof tab === "string") {
      root.toggleTabById(tab);
      return;
    }
    const idx = (tab >= 0 && tab < root.tabs.length) ? tab : 0;
    root.toggleTabById(root.tabs.length > 0 ? root.tabs[idx].id : "apps");
  }

  function toggle() {
    root.toggleTabById("apps");
  }

  function toggleBookmarks() {
    root.toggleTabById("bookmarks");
  }

  function toggleThemes() {
    root.toggleTabById("themes");
  }

  function togglePower() {
    root.toggleTabById("power");
  }

  function handleRowHover(list, index, item, mouseX, mouseY) {
    const pt = item.mapToItem(card, mouseX, mouseY);
    if (Math.abs(pt.x - root.lastHoverPos.x) < 1 && Math.abs(pt.y - root.lastHoverPos.y) < 1) {
      return;
    }
    root.lastHoverPos = pt;
    if (list.currentIndex !== index) {
      list.currentIndex = index;
    }
  }

  function moveSelection(delta) {
    let list = appList;
    let count = root.filteredApps.length;
    if (root.activeTabKind === "themes") {
      list = themeList;
      count = root.filteredThemes.length;
    } else if (root.activeTabKind === "json") {
      list = jsonList;
      count = root.filteredJsonItems.length;
    }
    if (count === 0) return;
    let next = list.currentIndex + delta;
    if (next < 0) next = count - 1;
    if (next >= count) next = 0;
    list.currentIndex = next;
    list.positionViewAtIndex(next, ListView.Contain);
  }

  function activateSelected() {
    if (root.activeTabKind === "themes") {
      root.applySelectedTheme();
    } else if (root.activeTabKind === "json") {
      root.runSelectedJsonItem();
    } else {
      root.launchSelected();
    }
  }

  function runJsonItem(tabId, entry) {
    if (!entry || !Array.isArray(entry.command) || entry.command.length === 0) return;
    root.recordUsage(tabId, entry.id || entry.name);
    root.hide();
    Quickshell.execDetached(root.expandCommand(entry.command));
  }

  function runSelectedJsonItem() {
    const tabObj = root.activeTabObj;
    if (!tabObj || tabObj.kind !== "json") return;
    const items = root.filteredJsonItems;
    if (items.length === 0) return;
    const idx = Math.max(0, Math.min(jsonList.currentIndex, items.length - 1));
    root.runJsonItem(tabObj.id, items[idx]);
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

  readonly property var filteredJsonItems: {
    const tabObj = root.activeTabObj;
    if (!tabObj || tabObj.kind !== "json" || !Array.isArray(tabObj.items)) return [];
    const q = root.query.trim().toLowerCase();
    const all = tabObj.items;
    const usageMap = root.sortUsage[tabObj.id];
    const now = root.sortNow;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const item = all[i];
      const name = (item.name || "").toLowerCase();
      const id = (item.id || "").toLowerCase();
      const subtitle = (item.subtitle || "").toLowerCase();
      const commandText = Array.isArray(item.command) ? item.command.join(" ").toLowerCase() : "";
      const freq = root.entryFrecency(usageMap, item.id || item.name, now);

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
          item: item,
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
      result.push(scored[i].item);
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

  onFilteredAppsChanged: {
    if (!appList) return;
    appList.currentIndex = 0;
    appList.positionViewAtBeginning();
  }

  onFilteredJsonItemsChanged: {
    if (!jsonList) return;
    jsonList.currentIndex = 0;
    jsonList.positionViewAtBeginning();
  }

  onFilteredThemesChanged: {
    if (!themeList) return;
    themeList.currentIndex = 0;
    themeList.positionViewAtBeginning();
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

      // Dynamic tab bar
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
          Layout.preferredHeight: 44
          Layout.preferredWidth: tabRow.implicitWidth + 8
          Layout.maximumWidth: parent.width
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: Theme.border

          Row {
            id: tabRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
              model: root.tabs

              delegate: Rectangle {
                id: tabPill
                required property var modelData
                readonly property bool isCurrent: root.activeTabObj !== null && root.activeTabObj.id === modelData.id
                readonly property color pillAccent: root.resolveAccentColor(modelData.accentKey)

                width: Math.max(70, tabContent.implicitWidth + 18)
                height: 36
                radius: Math.max(0, Theme.radius - 2)
                color: {
                  if (isCurrent) return pillAccent;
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
                    visible: tabPill.modelData.shortcut.length > 0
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
                  onClicked: root.switchTabById(tabPill.modelData.id)
                }
              }
            }
          }
        }

        Item {
          Layout.fillWidth: true
        }

        Text {
          visible: root.tabs.length <= 4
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

      // Built-in view: Apps
      ListView {
        id: appList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTabKind === "apps"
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
          color: selected ? Theme.surfaceHover : "transparent"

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
            onPositionChanged: mouse => root.handleRowHover(appList, appRow.index, appRow, mouse.x, mouse.y)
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

      // Built-in view: Themes
      ListView {
        id: themeList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTabKind === "themes"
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
          color: selected ? Theme.surfaceHover : (isActive ? Theme.surface : "transparent")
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
            onPositionChanged: mouse => root.handleRowHover(themeList, themeRow.index, themeRow, mouse.x, mouse.y)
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

      // Generic view for all auto-discovered JSON tabs (Bookmarks, Power, etc.)
      ColumnLayout {
        id: jsonTab
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTabKind === "json"
        spacing: 8

        ListView {
          id: jsonList
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          spacing: 6
          currentIndex: 0
          highlightFollowsCurrentItem: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.filteredJsonItems

          delegate: Rectangle {
            id: itemRow
            required property var modelData
            required property int index

            readonly property bool selected: jsonList.currentIndex === index
            readonly property bool tintIcon: Boolean(root.activeTabObj && root.activeTabObj.tintIcons)
            readonly property bool isBookmarkMode: Boolean(root.activeTabObj && root.activeTabObj.addMode === "bookmark")
            readonly property string iconSource: root.resolveUnifiedIconSource(modelData.icon, root.cachedFavicons)

            width: jsonList.width
            height: 54
            radius: Theme.radius
            color: selected ? Theme.surfaceHover : "transparent"

            Behavior on color {
              ColorAnimation {
                duration: 120
              }
            }

            Rectangle {
              visible: itemRow.selected
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: 3
              height: 26
              radius: Math.min(2, Theme.radius)
              color: root.tabAccent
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
                color: itemRow.selected ? Theme.bg : Theme.surface

                Image {
                  id: itemIconImg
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
                  source: itemRow.iconSource
                  visible: status === Image.Ready && !itemRow.tintIcon
                }

                MultiEffect {
                  anchors.fill: itemIconImg
                  source: itemIconImg
                  visible: itemIconImg.status === Image.Ready && itemRow.tintIcon
                  brightness: 1.0
                  colorization: 1.0
                  colorizationColor: itemRow.selected ? root.tabAccent : Theme.textMuted
                }

                BookmarkIcon {
                  anchors.centerIn: parent
                  width: 20
                  height: 20
                  visible: itemIconImg.status !== Image.Ready && itemRow.isBookmarkMode
                  strokeColor: itemRow.selected ? root.tabAccent : Theme.textMuted
                }

                Text {
                  anchors.centerIn: parent
                  visible: itemIconImg.status !== Image.Ready && !itemRow.isBookmarkMode
                  text: (itemRow.modelData.name || "?").charAt(0).toUpperCase()
                  color: itemRow.selected ? root.tabAccent : Theme.textMuted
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
                  text: itemRow.modelData.name
                  color: Theme.text
                  font.pixelSize: Theme.fontSize
                  font.weight: itemRow.selected ? Font.DemiBold : Font.Normal
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }

                Text {
                  Layout.fillWidth: true
                  visible: itemRow.modelData.subtitle.length > 0
                  text: itemRow.modelData.subtitle
                  color: Theme.textMuted
                  font.pixelSize: Theme.fontSizeSmall - 1
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }
              }
            }

            MouseArea {
              id: itemMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: mouse => root.handleRowHover(jsonList, itemRow.index, itemRow, mouse.x, mouse.y)
              onClicked: {
                if (root.activeTabObj) {
                  root.runJsonItem(root.activeTabObj.id, itemRow.modelData);
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            visible: jsonList.count === 0
            text: "No matching " + (root.activeTabObj ? root.activeTabObj.label.toLowerCase() : "items")
            color: Theme.textMuted
            font.pixelSize: Theme.fontSize
          }
        }

        // Always-visible Add bookmark bar (shown on tabs with addMode: "bookmark")
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 64
          visible: Boolean(root.activeTabObj && root.activeTabObj.writable && root.activeTabObj.addMode === "bookmark")
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: bookmarkUrlInput.activeFocus ? Theme.accent : Theme.border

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
                  text: "Paste URL (e.g. https://example.com)"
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
                  Keys.onBacktabPressed: searchInput.forceActiveFocus()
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
    }
  }
}
