import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
  id: root

  property bool shown: false
  property int activeTab: 0 // 0 = Apps, 1 = Bookmarks, 2 = WLAN, 3 = Bluetooth, 4 = Themes, 5 = Power
  property string query: ""
  property var usageStats: ({ apps: {}, bookmarks: {}, wlan: {}, bluetooth: {}, themes: {}, power: {} })
  property var sortUsage: ({ apps: {}, bookmarks: {}, wlan: {}, bluetooth: {}, themes: {}, power: {} })
  property real sortNow: Date.now()

  property string wlanState: "loading" // loading | enabled | disabled | unavailable
  property var wlanNetworks: []
  property bool wlanBusy: false
  property var pendingWifi: null

  property string btState: "loading" // loading | enabled | disabled | unavailable
  property var btDevices: []
  property bool btBusy: false

  property string statusMessage: ""
  property bool statusIsError: false

  readonly property int tabCount: 6
  readonly property string configDir: (Quickshell.env("HOME") || "") + "/.config/quickshell"
  readonly property string bookmarkOpener: configDir + "/open-bookmark.sh"
  readonly property string wlanScript: configDir + "/wlan.sh"
  readonly property string bluetoothScript: configDir + "/bluetooth.sh"
  readonly property color tabAccent: root.activeTab === 5 ? Theme.danger : Theme.accent
  readonly property string searchPlaceholder: {
    if (root.pendingWifi !== null) return "Password for " + root.pendingWifi.ssid + " (Enter to connect, Esc to cancel)";
    if (root.activeTab === 1) return "Search bookmarks...";
    if (root.activeTab === 2) return "Search Wi-Fi networks...";
    if (root.activeTab === 3) return "Search Bluetooth devices...";
    if (root.activeTab === 4) return "Search themes...";
    if (root.activeTab === 5) return "Search power actions...";
    return "Search apps...";
  }
  readonly property int activeResultCount: {
    if (root.activeTab === 1) return root.filteredBookmarks.length;
    if (root.activeTab === 2) return root.filteredWlanEntries.length;
    if (root.activeTab === 3) return root.filteredBtEntries.length;
    if (root.activeTab === 4) return root.filteredThemes.length;
    if (root.activeTab === 5) return root.filteredPowerActions.length;
    return root.filteredApps.length;
  }

  Timer {
    id: statusTimer
    interval: 4000
    repeat: false
    onTriggered: {
      root.statusMessage = "";
      root.statusIsError = false;
    }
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
    id: wlanListProc
    stdout: StdioCollector {
      onStreamFinished: root.parseWlanList(text)
    }
  }

  Process {
    id: wlanActionProc
    stdout: StdioCollector {
      onStreamFinished: root.handleWlanActionResult(text)
    }
  }

  Process {
    id: btListProc
    stdout: StdioCollector {
      onStreamFinished: root.parseBluetoothList(text)
    }
  }

  Process {
    id: btActionProc
    stdout: StdioCollector {
      onStreamFinished: root.handleBluetoothActionResult(text)
    }
  }

  readonly property var bookmarks: [
    {
      id: "youtube",
      name: "YouTube",
      url: "https://www.youtube.com",
      matchHost: "youtube.com",
      subtitle: "youtube.com",
      accent: Theme.danger
    },
    {
      id: "mdblist",
      name: "MDBList",
      url: "https://mdblist.com",
      matchHost: "mdblist.com",
      subtitle: "mdblist.com",
      accent: Theme.warning
    },
    {
      id: "gemini",
      name: "Gemini",
      url: "https://gemini.google.com",
      matchHost: "gemini.google.com",
      subtitle: "gemini.google.com",
      accent: Theme.accent
    },
    {
      id: "antigravity",
      name: "Antigravity",
      url: "https://antigravity.google.com",
      matchHost: "antigravity.google.com",
      subtitle: "antigravity.google.com",
      accent: Theme.success
    }
  ]

  readonly property var powerActions: [
    {
      id: "reload",
      name: "Reload",
      subtitle: "Reload Hyprland, Kitty & restart Quickshell",
      accent: Theme.success
    },
    {
      id: "logout",
      name: "Logout",
      subtitle: "Exit Hyprland session",
      accent: Theme.accent
    },
    {
      id: "suspend",
      name: "Suspend",
      subtitle: "Put system to sleep",
      accent: Theme.warning
    },
    {
      id: "reboot",
      name: "Reboot",
      subtitle: "Restart the computer",
      accent: Theme.warning
    },
    {
      id: "shutdown",
      name: "Shutdown",
      subtitle: "Power off the computer",
      accent: Theme.danger
    }
  ]

  component BookmarkIcon: Canvas {
    property string iconId: ""
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onIconIdChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.fillStyle = strokeColor;
      ctx.lineWidth = 2.1;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      if (iconId === "youtube") {
        ctx.beginPath();
        ctx.roundedRect(3.5, 6.5, 21, 15, 4, 4);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(12, 10.5);
        ctx.lineTo(18, 14);
        ctx.lineTo(12, 17.5);
        ctx.closePath();
        ctx.fill();
      } else if (iconId === "mdblist") {
        ctx.beginPath();
        ctx.roundedRect(4.5, 5.5, 19, 17, 2.5, 2.5);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(9, 10.5);
        ctx.lineTo(19, 10.5);
        ctx.moveTo(9, 14);
        ctx.lineTo(19, 14);
        ctx.moveTo(9, 17.5);
        ctx.lineTo(15.5, 17.5);
        ctx.stroke();
      } else if (iconId === "gemini") {
        ctx.beginPath();
        ctx.moveTo(14, 4.5);
        ctx.quadraticCurveTo(14, 14, 23.5, 14);
        ctx.quadraticCurveTo(14, 14, 14, 23.5);
        ctx.quadraticCurveTo(14, 14, 4.5, 14);
        ctx.quadraticCurveTo(14, 14, 14, 4.5);
        ctx.closePath();
        ctx.stroke();
      } else if (iconId === "antigravity") {
        ctx.beginPath();
        ctx.moveTo(6.5, 21.5);
        ctx.lineTo(14, 6);
        ctx.lineTo(21.5, 21.5);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(14, 16, 4.5, Math.PI * 1.15, Math.PI * 1.85, false);
        ctx.stroke();
      } else {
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
  }

  component WlanIcon: Canvas {
    property string kind: "network"
    property int signal: 100
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onKindChanged: requestPaint()
    onSignalChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.fillStyle = strokeColor;
      ctx.lineWidth = 2.1;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      if (kind === "rescan") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 1.1, Math.PI * 1.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(21.1, 6.4);
        ctx.lineTo(21.1, 10.4);
        ctx.lineTo(17.3, 10.4);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 0.1, Math.PI * 0.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(6.9, 21.6);
        ctx.lineTo(6.9, 17.6);
        ctx.lineTo(10.7, 17.6);
        ctx.stroke();
      } else {
        const lvl = kind === "toggle" ? 100 : signal;
        // Outer arc
        ctx.globalAlpha = lvl >= 65 ? 1.0 : 0.28;
        ctx.beginPath();
        ctx.arc(14, 20.5, 12.5, Math.PI * 1.24, Math.PI * 1.76, false);
        ctx.stroke();
        // Middle arc
        ctx.globalAlpha = lvl >= 35 ? 1.0 : 0.28;
        ctx.beginPath();
        ctx.arc(14, 20.5, 8.2, Math.PI * 1.24, Math.PI * 1.76, false);
        ctx.stroke();
        // Inner arc
        ctx.globalAlpha = lvl >= 10 ? 1.0 : 0.28;
        ctx.beginPath();
        ctx.arc(14, 20.5, 4.2, Math.PI * 1.24, Math.PI * 1.76, false);
        ctx.stroke();
        // Dot
        ctx.globalAlpha = 1.0;
        ctx.beginPath();
        ctx.arc(14, 21, 1.4, 0, Math.PI * 2, false);
        ctx.fill();
      }
    }
  }

  component BluetoothIcon: Canvas {
    property string kind: "device"
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onKindChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.lineWidth = 2.1;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      if (kind === "scan") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 1.1, Math.PI * 1.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(21.1, 6.4);
        ctx.lineTo(21.1, 10.4);
        ctx.lineTo(17.3, 10.4);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 0.1, Math.PI * 0.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(6.9, 21.6);
        ctx.lineTo(6.9, 17.6);
        ctx.lineTo(10.7, 17.6);
        ctx.stroke();
      } else {
        ctx.beginPath();
        ctx.moveTo(9, 9.5);
        ctx.lineTo(19, 18.5);
        ctx.lineTo(14, 23);
        ctx.lineTo(14, 5);
        ctx.lineTo(19, 9.5);
        ctx.lineTo(9, 18.5);
        ctx.stroke();
      }
    }
  }

  component PowerIcon: Canvas {
    property string iconId: ""
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onIconIdChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.lineWidth = 2.2;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      if (iconId === "reload") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 1.1, Math.PI * 1.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(21.1, 6.4);
        ctx.lineTo(21.1, 10.4);
        ctx.lineTo(17.3, 10.4);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 0.1, Math.PI * 0.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(6.9, 21.6);
        ctx.lineTo(6.9, 17.6);
        ctx.lineTo(10.7, 17.6);
        ctx.stroke();
      } else if (iconId === "shutdown") {
        ctx.beginPath();
        ctx.arc(14, 15, 8.5, -Math.PI * 0.25, Math.PI * 1.25, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(14, 4.5);
        ctx.lineTo(14, 13.5);
        ctx.stroke();
      } else if (iconId === "reboot") {
        ctx.beginPath();
        ctx.arc(14, 14, 8.5, Math.PI * 0.2, Math.PI * 1.75, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(20, 4);
        ctx.lineTo(20, 8);
        ctx.lineTo(16, 8);
        ctx.stroke();
      } else if (iconId === "suspend") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, 0.24, -1.81, false);
        ctx.arc(18, 10, 7, 3.71, 1.00, true);
        ctx.closePath();
        ctx.stroke();
      } else if (iconId === "logout") {
        ctx.beginPath();
        ctx.moveTo(14, 5.5);
        ctx.lineTo(7, 5.5);
        ctx.lineTo(7, 22.5);
        ctx.lineTo(14, 22.5);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(12, 14);
        ctx.lineTo(22.5, 14);
        ctx.moveTo(18.5, 10);
        ctx.lineTo(22.5, 14);
        ctx.lineTo(18.5, 18);
        ctx.stroke();
      }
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
      wlan: root.normalizeBucket(stats && stats.wlan),
      bluetooth: root.normalizeBucket(stats && stats.bluetooth),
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

  function showStatus(msg, isError, autoClear) {
    statusTimer.stop();
    root.statusMessage = msg || "";
    root.statusIsError = !!isError;
    if (autoClear && root.statusMessage.length > 0) {
      statusTimer.restart();
    }
  }

  function clearStatus() {
    statusTimer.stop();
    root.statusMessage = "";
    root.statusIsError = false;
  }

  function focusSearch() {
    Qt.callLater(() => searchInput.forceActiveFocus());
  }

  function resetSelections() {
    appList.currentIndex = 0;
    bookmarkList.currentIndex = 0;
    wlanList.currentIndex = 0;
    btList.currentIndex = 0;
    themeList.currentIndex = 0;
    powerList.currentIndex = 0;
    Qt.callLater(() => {
      if (root.activeTab === 0) {
        appList.positionViewAtBeginning();
      } else if (root.activeTab === 1) {
        bookmarkList.positionViewAtBeginning();
      } else if (root.activeTab === 2) {
        wlanList.positionViewAtBeginning();
      } else if (root.activeTab === 3) {
        btList.positionViewAtBeginning();
      } else if (root.activeTab === 4) {
        themeList.positionViewAtBeginning();
      } else if (root.activeTab === 5) {
        powerList.positionViewAtBeginning();
      }
    });
  }

  function refreshActiveDynamicTab() {
    if (root.activeTab === 2) {
      root.refreshWlan(false);
    } else if (root.activeTab === 3) {
      root.refreshBluetooth(false);
    }
  }

  function switchTab(tab) {
    root.activeTab = ((tab % root.tabCount) + root.tabCount) % root.tabCount;
    root.pendingWifi = null;
    root.query = "";
    searchInput.text = "";
    root.clearStatus();
    root.refreshSortUsage();
    root.resetSelections();
    root.refreshActiveDynamicTab();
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
    root.pendingWifi = null;
    root.query = "";
    searchInput.text = "";
    root.clearStatus();
    root.activeTab = targetTab;
    root.refreshSortUsage();
    root.shown = true;
    root.resetSelections();
    root.refreshActiveDynamicTab();
    root.focusSearch();
  }

  function hide() {
    root.pendingWifi = null;
    root.clearStatus();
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

  function toggleWlan() {
    root.toggleTab(2);
  }

  function toggleBluetooth() {
    root.toggleTab(3);
  }

  function toggleThemes() {
    root.toggleTab(4);
  }

  function togglePower() {
    root.toggleTab(5);
  }

  function moveSelection(delta) {
    if (root.pendingWifi !== null) return;
    let list = appList;
    let count = root.filteredApps.length;
    if (root.activeTab === 1) {
      list = bookmarkList;
      count = root.filteredBookmarks.length;
    } else if (root.activeTab === 2) {
      list = wlanList;
      count = root.filteredWlanEntries.length;
    } else if (root.activeTab === 3) {
      list = btList;
      count = root.filteredBtEntries.length;
    } else if (root.activeTab === 4) {
      list = themeList;
      count = root.filteredThemes.length;
    } else if (root.activeTab === 5) {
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
    if (root.pendingWifi !== null) {
      root.submitWifiPassword();
      return;
    }
    if (root.activeTab === 0) {
      root.launchSelected();
    } else if (root.activeTab === 1) {
      root.openSelectedBookmark();
    } else if (root.activeTab === 2) {
      root.activateSelectedWlan();
    } else if (root.activeTab === 3) {
      root.activateSelectedBt();
    } else if (root.activeTab === 4) {
      root.applySelectedTheme();
    } else if (root.activeTab === 5) {
      root.runSelectedPower();
    }
  }

  function openBookmark(entry) {
    if (!entry || !entry.url) return;
    root.recordUsage("bookmarks", entry.id || entry.url);
    root.hide();
    Quickshell.execDetached(["sh", root.bookmarkOpener, entry.url, entry.matchHost || ""]);
  }

  function openSelectedBookmark() {
    const items = root.filteredBookmarks;
    if (items.length === 0) return;
    const idx = Math.max(0, Math.min(bookmarkList.currentIndex, items.length - 1));
    root.openBookmark(items[idx]);
  }

  function refreshWlan(rescan) {
    root.wlanBusy = true;
    if (rescan) {
      root.showStatus("Scanning Wi-Fi networks...", false, false);
    }
    wlanListProc.exec(["sh", root.wlanScript, rescan ? "rescan" : "list"]);
  }

  function parseWlanList(output) {
    root.wlanBusy = false;
    const lines = (output || "").split("\n");
    let state = "unavailable";
    const nets = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (!line) continue;
      const parts = line.split("\t");
      if (parts[0] === "STATE" && parts.length >= 2) {
        state = parts[1].trim();
      } else if (parts[0] === "NET" && parts.length >= 6) {
        const ssid = parts.slice(5).join("\t");
        if (!ssid) continue;
        nets.push({
          ssid: ssid,
          active: parts[1] === "1",
          saved: parts[2] === "1",
          signal: parseInt(parts[3], 10) || 0,
          security: (parts[4] || "").trim()
        });
      }
    }
    root.wlanState = state;
    root.wlanNetworks = nets;
    if (root.statusMessage === "Scanning Wi-Fi networks...") {
      root.clearStatus();
    }
  }

  function handleWlanActionResult(output) {
    root.wlanBusy = false;
    const line = (output || "").trim().split("\n")[0] || "";
    const parts = line.split("\t");
    if (parts[0] === "ERR") {
      root.showStatus(parts.slice(1).join(" ") || "Wi-Fi action failed", true, true);
    } else if (parts[0] === "OK") {
      root.showStatus(parts.slice(1).join(" "), false, true);
    }
    root.refreshWlan(false);
  }

  function cancelWifiPassword() {
    root.pendingWifi = null;
    searchInput.text = root.query;
    root.focusSearch();
  }

  function submitWifiPassword() {
    if (!root.pendingWifi) return;
    const ssid = root.pendingWifi.ssid;
    const pass = searchInput.text;
    root.pendingWifi = null;
    searchInput.text = "";
    root.query = "";
    if (!pass || pass.length === 0) {
      root.showStatus("Cancelled: password was empty", true, true);
      root.focusSearch();
      return;
    }
    root.recordUsage("wlan", ssid);
    root.wlanBusy = true;
    root.showStatus("Connecting to " + ssid + "...", false, false);
    wlanActionProc.exec(["sh", root.wlanScript, "connect", ssid, pass]);
    root.focusSearch();
  }

  function activateWlanEntry(entry) {
    if (!entry) return;
    if (entry.kind === "rescan") {
      root.refreshWlan(true);
      return;
    }
    if (entry.kind === "toggle") {
      root.wlanBusy = true;
      root.showStatus(entry.targetState === "on" ? "Turning Wi-Fi on..." : "Turning Wi-Fi off...", false, false);
      wlanActionProc.exec(["sh", root.wlanScript, "toggle", entry.targetState]);
      return;
    }
    if (entry.kind === "network") {
      root.recordUsage("wlan", entry.ssid);
      if (entry.active) {
        root.wlanBusy = true;
        root.showStatus("Disconnecting from " + entry.ssid + "...", false, false);
        wlanActionProc.exec(["sh", root.wlanScript, "disconnect", entry.ssid]);
        return;
      }
      const isSecured = entry.security && entry.security !== "--" && entry.security.length > 0;
      if (isSecured && !entry.saved) {
        root.pendingWifi = { ssid: entry.ssid, security: entry.security };
        searchInput.text = "";
        root.focusSearch();
        return;
      }
      root.wlanBusy = true;
      root.showStatus("Connecting to " + entry.ssid + "...", false, false);
      wlanActionProc.exec(["sh", root.wlanScript, "connect", entry.ssid]);
    }
  }

  function activateSelectedWlan() {
    const items = root.filteredWlanEntries;
    if (items.length === 0) return;
    const idx = Math.max(0, Math.min(wlanList.currentIndex, items.length - 1));
    root.activateWlanEntry(items[idx]);
  }

  function refreshBluetooth(scan) {
    root.btBusy = true;
    if (scan) {
      root.showStatus("Scanning for Bluetooth devices...", false, false);
    }
    btListProc.exec(["sh", root.bluetoothScript, scan ? "scan" : "list"]);
  }

  function parseBluetoothList(output) {
    root.btBusy = false;
    const lines = (output || "").split("\n");
    let state = "unavailable";
    const devs = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (!line) continue;
      const parts = line.split("\t");
      if (parts[0] === "STATE" && parts.length >= 2) {
        state = parts[1].trim();
      } else if (parts[0] === "DEV" && parts.length >= 7) {
        const mac = parts[5];
        const name = parts.slice(6).join("\t") || mac;
        if (!mac) continue;
        devs.push({
          mac: mac,
          name: name,
          connected: parts[1] === "1",
          paired: parts[2] === "1",
          battery: (parts[3] || "").trim(),
          icon: (parts[4] || "").trim()
        });
      }
    }
    root.btState = state;
    root.btDevices = devs;
    if (root.statusMessage === "Scanning for Bluetooth devices...") {
      root.clearStatus();
    }
  }

  function handleBluetoothActionResult(output) {
    root.btBusy = false;
    const line = (output || "").trim().split("\n")[0] || "";
    const parts = line.split("\t");
    if (parts[0] === "ERR") {
      root.showStatus(parts.slice(1).join(" ") || "Bluetooth action failed", true, true);
    } else if (parts[0] === "OK") {
      root.showStatus(parts.slice(1).join(" "), false, true);
    }
    root.refreshBluetooth(false);
  }

  function activateBtEntry(entry) {
    if (!entry) return;
    if (entry.kind === "scan") {
      root.refreshBluetooth(true);
      return;
    }
    if (entry.kind === "toggle") {
      root.btBusy = true;
      root.showStatus(entry.targetState === "on" ? "Turning Bluetooth on..." : "Turning Bluetooth off...", false, false);
      btActionProc.exec(["sh", root.bluetoothScript, "toggle", entry.targetState]);
      return;
    }
    if (entry.kind === "device") {
      root.recordUsage("bluetooth", entry.mac);
      root.btBusy = true;
      if (entry.connected) {
        root.showStatus("Disconnecting " + entry.name + "...", false, false);
        btActionProc.exec(["sh", root.bluetoothScript, "disconnect", entry.mac]);
      } else {
        root.showStatus((entry.paired ? "Connecting " : "Pairing ") + entry.name + "...", false, false);
        btActionProc.exec(["sh", root.bluetoothScript, "connect", entry.mac]);
      }
    }
  }

  function activateSelectedBt() {
    const items = root.filteredBtEntries;
    if (items.length === 0) return;
    const idx = Math.max(0, Math.min(btList.currentIndex, items.length - 1));
    root.activateBtEntry(items[idx]);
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

  function runPowerAction(actionId) {
    if (!actionId) return;
    root.recordUsage("power", actionId);
    root.hide();
    if (actionId === "reload") {
      Quickshell.execDetached([
        "sh",
        "-c",
        "hyprctl reload; pkill -USR1 -x kitty 2>/dev/null || pkill -USR1 -x .kitty-wrapped 2>/dev/null || true; qs kill; sleep 0.3; exec quickshell"
      ]);
    } else if (actionId === "logout") {
      Hyprland.dispatch("hl.dsp.exit()");
    } else if (actionId === "suspend") {
      Quickshell.execDetached(["systemctl", "suspend"]);
    } else if (actionId === "reboot") {
      Quickshell.execDetached(["systemctl", "reboot"]);
    } else if (actionId === "shutdown") {
      Quickshell.execDetached(["systemctl", "poweroff"]);
    }
  }

  function runSelectedPower() {
    const actions = root.filteredPowerActions;
    if (actions.length === 0) return;
    const idx = Math.max(0, Math.min(powerList.currentIndex, actions.length - 1));
    root.runPowerAction(actions[idx].id);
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
      const url = (bookmark.url || "").toLowerCase();
      const freq = root.entryFrecency(usageMap, bookmark.id || bookmark.url, now);

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q) || id.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 1;
      } else if (subtitle.indexOf(q) !== -1 || url.indexOf(q) !== -1) {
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

  readonly property var filteredWlanEntries: {
    const q = root.query.trim().toLowerCase();
    const state = root.wlanState;
    const nets = root.wlanNetworks;
    const usageMap = root.sortUsage.wlan;
    const now = root.sortNow;
    const items = [];

    if (state === "enabled") {
      for (let i = 0; i < nets.length; i++) {
        const net = nets[i];
        const secLabel = (net.security && net.security !== "--") ? net.security : "Open";
        const subParts = [];
        if (net.active) subParts.push("Connected");
        else if (net.saved) subParts.push("Saved");
        subParts.push(net.signal + "%");
        subParts.push(secLabel);
        items.push({
          kind: "network",
          group: 0,
          id: net.ssid,
          ssid: net.ssid,
          name: net.ssid,
          subtitle: subParts.join(" · "),
          active: net.active,
          saved: net.saved,
          signal: net.signal,
          security: net.security,
          accent: net.active ? Theme.success : Theme.accent
        });
      }
      items.push({
        kind: "rescan",
        group: 1,
        id: "__rescan__",
        name: "Rescan Wi-Fi",
        subtitle: "Search for nearby wireless networks",
        active: false,
        saved: false,
        signal: 100,
        security: "",
        accent: Theme.accent
      });
      items.push({
        kind: "toggle",
        group: 1,
        id: "__toggle__",
        targetState: "off",
        name: "Turn Wi-Fi Off",
        subtitle: "Disable wireless radio",
        active: false,
        saved: false,
        signal: 0,
        security: "",
        accent: Theme.warning
      });
    } else if (state === "disabled") {
      items.push({
        kind: "toggle",
        group: 0,
        id: "__toggle__",
        targetState: "on",
        name: "Turn Wi-Fi On",
        subtitle: "Enable wireless radio",
        active: false,
        saved: false,
        signal: 100,
        security: "",
        accent: Theme.success
      });
    }

    const scored = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const name = item.name.toLowerCase();
      const subtitle = item.subtitle.toLowerCase();
      const freq = item.kind === "network"
        ? root.entryFrecency(usageMap, item.ssid, now)
        : { score: 0, lastUsed: 0 };

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1) {
        rank = 1;
      } else if (subtitle.indexOf(q) !== -1) {
        rank = 2;
      }

      if (rank !== -1) {
        scored.push({
          item: item,
          rank: rank,
          group: q.length === 0 ? item.group : 0,
          score: freq.score,
          lastUsed: freq.lastUsed,
          active: item.active ? 1 : 0,
          saved: item.saved ? 1 : 0,
          signal: item.signal,
          name: name,
          order: i
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.group !== b.group) return a.group - b.group;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      if (a.active !== b.active) return b.active - a.active;
      if (a.saved !== b.saved) return b.saved - a.saved;
      if (a.signal !== b.signal) return b.signal - a.signal;
      if (a.group === 1) return a.order - b.order;
      return a.name.localeCompare(b.name);
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].item);
    }
    return result;
  }

  readonly property var filteredBtEntries: {
    const q = root.query.trim().toLowerCase();
    const state = root.btState;
    const devs = root.btDevices;
    const usageMap = root.sortUsage.bluetooth;
    const now = root.sortNow;
    const items = [];

    if (state === "enabled") {
      for (let i = 0; i < devs.length; i++) {
        const dev = devs[i];
        const subParts = [];
        if (dev.connected) subParts.push("Connected");
        else if (dev.paired) subParts.push("Paired");
        else subParts.push("Available");
        if (dev.battery && dev.battery.length > 0) subParts.push(dev.battery + "%");
        subParts.push(dev.mac);
        items.push({
          kind: "device",
          group: 0,
          id: dev.mac,
          mac: dev.mac,
          name: dev.name,
          subtitle: subParts.join(" · "),
          connected: dev.connected,
          paired: dev.paired,
          battery: dev.battery,
          accent: dev.connected ? Theme.success : Theme.accent
        });
      }
      items.push({
        kind: "scan",
        group: 1,
        id: "__scan__",
        mac: "",
        name: "Scan for Devices",
        subtitle: "Discover nearby Bluetooth devices (6s)",
        connected: false,
        paired: false,
        battery: "",
        accent: Theme.accent
      });
      items.push({
        kind: "toggle",
        group: 1,
        id: "__toggle__",
        mac: "",
        targetState: "off",
        name: "Turn Bluetooth Off",
        subtitle: "Power off Bluetooth adapter",
        connected: false,
        paired: false,
        battery: "",
        accent: Theme.warning
      });
    } else if (state === "disabled") {
      items.push({
        kind: "toggle",
        group: 0,
        id: "__toggle__",
        mac: "",
        targetState: "on",
        name: "Turn Bluetooth On",
        subtitle: "Power on Bluetooth adapter",
        connected: false,
        paired: false,
        battery: "",
        accent: Theme.success
      });
    }

    const scored = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const name = item.name.toLowerCase();
      const subtitle = item.subtitle.toLowerCase();
      const freq = item.kind === "device"
        ? root.entryFrecency(usageMap, item.mac, now)
        : { score: 0, lastUsed: 0 };

      let rank = -1;
      if (q.length === 0) {
        rank = 0;
      } else if (name.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1) {
        rank = 1;
      } else if (subtitle.indexOf(q) !== -1) {
        rank = 2;
      }

      if (rank !== -1) {
        scored.push({
          item: item,
          rank: rank,
          group: q.length === 0 ? item.group : 0,
          score: freq.score,
          lastUsed: freq.lastUsed,
          connected: item.connected ? 1 : 0,
          paired: item.paired ? 1 : 0,
          name: name,
          order: i
        });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      if (a.group !== b.group) return a.group - b.group;
      if (a.score !== b.score) return b.score - a.score;
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed;
      if (a.connected !== b.connected) return b.connected - a.connected;
      if (a.paired !== b.paired) return b.paired - a.paired;
      if (a.group === 1) return a.order - b.order;
      return a.name.localeCompare(b.name);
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

  onFilteredWlanEntriesChanged: {
    if (!wlanList) return;
    wlanList.currentIndex = 0;
    wlanList.positionViewAtBeginning();
  }

  onFilteredBtEntriesChanged: {
    if (!btList) return;
    btList.currentIndex = 0;
    btList.positionViewAtBeginning();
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
    width: Math.min(660, parent.width - 40)
    height: Math.min(500, parent.height - 80)
    radius: Theme.radiusLarge
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.border

    Keys.onEscapePressed: {
      if (root.pendingWifi !== null) {
        root.cancelWifiPassword();
      } else {
        root.hide();
      }
    }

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
                { label: "WLAN", shortcut: "Super+Shift+W", tabIndex: 2 },
                { label: "Bluetooth", shortcut: "Super+Shift+B", tabIndex: 3 },
                { label: "Themes", shortcut: "Super+T", tabIndex: 4 },
                { label: "Power", shortcut: "Super+P", tabIndex: 5 }
              ]

              delegate: Rectangle {
                id: tabPill
                required property var modelData
                readonly property bool isCurrent: root.activeTab === modelData.tabIndex

                width: Math.max(64, tabContent.implicitWidth + 16)
                height: 36
                radius: Math.max(0, Theme.radius - 2)
                color: {
                  if (isCurrent) return modelData.tabIndex === 5 ? Theme.danger : Theme.accent;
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
        border.color: searchInput.activeFocus
          ? (root.pendingWifi !== null ? Theme.warning : root.tabAccent)
          : Theme.border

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
            text: root.pendingWifi !== null ? "*" : ">"
            color: root.pendingWifi !== null ? Theme.warning : root.tabAccent
            font.pixelSize: Theme.fontSize + 1
            font.bold: true
          }

          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              text: root.searchPlaceholder
              color: Theme.textDim
              font.pixelSize: Theme.fontSize
              elide: Text.ElideRight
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
              echoMode: root.pendingWifi !== null ? TextInput.Password : TextInput.Normal
              clip: true

              onTextChanged: {
                if (root.pendingWifi === null) {
                  root.query = text;
                }
              }

              Keys.onEscapePressed: {
                if (root.pendingWifi !== null) {
                  root.cancelWifiPassword();
                } else {
                  root.hide();
                }
              }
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
            visible: root.pendingWifi === null
            text: root.activeResultCount.toString()
            color: Theme.textDim
            font.pixelSize: Theme.fontSizeSmall
          }
        }
      }

      // Subtle status banner for async WLAN / Bluetooth operations
      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        visible: root.statusMessage.length > 0 && (root.activeTab === 2 || root.activeTab === 3)
        radius: Theme.radius
        color: Theme.surface
        border.width: 1
        border.color: root.statusIsError ? Theme.danger : Theme.border

        Text {
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: 10
          anchors.rightMargin: 10
          text: root.statusMessage
          color: root.statusIsError ? Theme.danger : Theme.textMuted
          font.pixelSize: Theme.fontSizeSmall - 1
          elide: Text.ElideRight
          maximumLineCount: 1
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
      ListView {
        id: bookmarkList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 1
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
            color: bookmarkRow.modelData.accent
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

              BookmarkIcon {
                anchors.centerIn: parent
                width: 20
                height: 20
                iconId: bookmarkRow.modelData.id
                strokeColor: (bookmarkRow.selected || bookmarkMouse.containsMouse) ? bookmarkRow.modelData.accent : Theme.textMuted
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

      // Tab 2: WLAN
      ListView {
        id: wlanList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 2
        clip: true
        spacing: 6
        currentIndex: 0
        highlightFollowsCurrentItem: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.filteredWlanEntries

        delegate: Rectangle {
          id: wlanRow
          required property var modelData
          required property int index

          readonly property bool isActive: modelData.active === true
          readonly property bool selected: wlanList.currentIndex === index

          width: wlanList.width
          height: 54
          radius: Theme.radius
          color: {
            if (selected) return Theme.surfaceHover;
            if (wlanMouse.containsMouse || isActive) return Theme.surface;
            return "transparent";
          }
          border.width: isActive ? 1 : 0
          border.color: Theme.success

          Behavior on color {
            ColorAnimation {
              duration: 120
            }
          }

          Rectangle {
            visible: wlanRow.selected || wlanRow.isActive
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 26
            radius: Math.min(2, Theme.radius)
            color: wlanRow.modelData.accent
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
              color: wlanRow.selected ? Theme.bg : Theme.surface

              WlanIcon {
                anchors.centerIn: parent
                width: 20
                height: 20
                kind: wlanRow.modelData.kind
                signal: wlanRow.modelData.signal
                strokeColor: (wlanRow.selected || wlanRow.isActive || wlanMouse.containsMouse)
                  ? wlanRow.modelData.accent
                  : Theme.textMuted
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 2

              Text {
                Layout.fillWidth: true
                text: wlanRow.modelData.name
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: (wlanRow.isActive || wlanRow.selected) ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              Text {
                Layout.fillWidth: true
                text: wlanRow.modelData.subtitle
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
                maximumLineCount: 1
              }
            }

            Rectangle {
              visible: wlanRow.isActive
              Layout.preferredWidth: wlanConnLabel.implicitWidth + 14
              Layout.preferredHeight: 22
              Layout.alignment: Qt.AlignVCenter
              radius: Math.max(0, Theme.radius - 2)
              color: Theme.success

              Text {
                id: wlanConnLabel
                anchors.centerIn: parent
                text: "Connected"
                color: Theme.accentText
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: Font.DemiBold
              }
            }
          }

          MouseArea {
            id: wlanMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              wlanList.currentIndex = wlanRow.index;
              root.activateWlanEntry(wlanRow.modelData);
              searchInput.forceActiveFocus();
            }
          }
        }

        Text {
          anchors.centerIn: parent
          visible: wlanList.count === 0
          text: {
            if (root.wlanState === "loading") return "Loading Wi-Fi...";
            if (root.wlanState === "unavailable") return "Wi-Fi unavailable";
            return "No matching Wi-Fi networks";
          }
          color: Theme.textMuted
          font.pixelSize: Theme.fontSize
        }
      }

      // Tab 3: Bluetooth
      ListView {
        id: btList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 3
        clip: true
        spacing: 6
        currentIndex: 0
        highlightFollowsCurrentItem: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.filteredBtEntries

        delegate: Rectangle {
          id: btRow
          required property var modelData
          required property int index

          readonly property bool isConnected: modelData.connected === true
          readonly property bool selected: btList.currentIndex === index

          width: btList.width
          height: 54
          radius: Theme.radius
          color: {
            if (selected) return Theme.surfaceHover;
            if (btMouse.containsMouse || isConnected) return Theme.surface;
            return "transparent";
          }
          border.width: isConnected ? 1 : 0
          border.color: Theme.success

          Behavior on color {
            ColorAnimation {
              duration: 120
            }
          }

          Rectangle {
            visible: btRow.selected || btRow.isConnected
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 26
            radius: Math.min(2, Theme.radius)
            color: btRow.modelData.accent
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
              color: btRow.selected ? Theme.bg : Theme.surface

              BluetoothIcon {
                anchors.centerIn: parent
                width: 20
                height: 20
                kind: btRow.modelData.kind
                strokeColor: (btRow.selected || btRow.isConnected || btMouse.containsMouse)
                  ? btRow.modelData.accent
                  : Theme.textMuted
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 2

              Text {
                Layout.fillWidth: true
                text: btRow.modelData.name
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: (btRow.isConnected || btRow.selected) ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              Text {
                Layout.fillWidth: true
                text: btRow.modelData.subtitle
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
                maximumLineCount: 1
              }
            }

            Rectangle {
              visible: btRow.isConnected
              Layout.preferredWidth: btConnLabel.implicitWidth + 14
              Layout.preferredHeight: 22
              Layout.alignment: Qt.AlignVCenter
              radius: Math.max(0, Theme.radius - 2)
              color: Theme.success

              Text {
                id: btConnLabel
                anchors.centerIn: parent
                text: "Connected"
                color: Theme.accentText
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: Font.DemiBold
              }
            }
          }

          MouseArea {
            id: btMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              btList.currentIndex = btRow.index;
              root.activateBtEntry(btRow.modelData);
              searchInput.forceActiveFocus();
            }
          }
        }

        Text {
          anchors.centerIn: parent
          visible: btList.count === 0
          text: {
            if (root.btState === "loading") return "Loading Bluetooth...";
            if (root.btState === "unavailable") return "Bluetooth unavailable";
            return "No matching Bluetooth devices";
          }
          color: Theme.textMuted
          font.pixelSize: Theme.fontSize
        }
      }

      // Tab 4: Themes
      ListView {
        id: themeList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 4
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

      // Tab 5: Power
      ListView {
        id: powerList
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 5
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
            color: powerRow.modelData.accent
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

              PowerIcon {
                anchors.centerIn: parent
                width: 20
                height: 20
                iconId: powerRow.modelData.id
                strokeColor: (powerRow.selected || powerMouse.containsMouse) ? powerRow.modelData.accent : Theme.textMuted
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
            onClicked: root.runPowerAction(powerRow.modelData.id)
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
