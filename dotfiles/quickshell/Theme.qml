pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
  id: root

  readonly property string stateDir: (Quickshell.env("HOME") || "") + "/.local/state/quickshell"
  property string currentId: "midnight"

  readonly property var themes: [
    {
      id: "midnight",
      name: "Midnight Cyan",
      tagline: "Dark · Obsidian, Cyan & Mint",
      isLight: false,
      radius: 6,
      radiusLarge: 10,
      bg: "#e6111318",
      bgCard: "#f2111318",
      scrim: "#66000000",
      surface: "#1c2029",
      surfaceHover: "#262c38",
      border: "#2a303d",
      text: "#e6edf3",
      textMuted: "#8b949e",
      textDim: "#525a66",
      accent: "#33ccff",
      accentText: "#0b0e14",
      success: "#00ff99",
      warning: "#f5b851",
      danger: "#f87171",
      hyprBorder1: "33ccffee",
      hyprBorder2: "00ff99ee",
      hyprInactive: "595959aa",
      hyprRounding: 10,
      kittyBg: "#111318",
      kittyFg: "#e6edf3",
      kittyCursor: "#33ccff",
      kittySelBg: "#262c38",
      kittySelFg: "#e6edf3",
      kittyColors: [
        "#1c2029", "#f87171", "#00ff99", "#f5b851", "#33ccff", "#c084fc", "#22d3ee", "#cbd5e1",
        "#525a66", "#fca5a5", "#6ee7b7", "#fcd34d", "#7dd3fc", "#d8b4fe", "#67e8f9", "#f8fafc"
      ]
    },
    {
      id: "paper",
      name: "Alabaster Paper",
      tagline: "Light · Warm Editorial Ink",
      isLight: true,
      radius: 6,
      radiusLarge: 10,
      bg: "#eef6f4ef",
      bgCard: "#faf6f4ef",
      scrim: "#4d1b1917",
      surface: "#eae5db",
      surfaceHover: "#dfd8cb",
      border: "#cfc7b8",
      text: "#1c1917",
      textMuted: "#57534e",
      textDim: "#8c857b",
      accent: "#2563eb",
      accentText: "#ffffff",
      success: "#15803d",
      warning: "#b45309",
      danger: "#dc2626",
      hyprBorder1: "2563ebee",
      hyprBorder2: "0ea5e9ee",
      hyprInactive: "cfc7b8bb",
      hyprRounding: 8,
      kittyBg: "#f6f4ef",
      kittyFg: "#1c1917",
      kittyCursor: "#2563eb",
      kittySelBg: "#dbeafe",
      kittySelFg: "#1c1917",
      kittyColors: [
        "#292524", "#dc2626", "#15803d", "#b45309", "#2563eb", "#7c3aed", "#0e7490", "#d6d3d1",
        "#57534e", "#ef4444", "#16a34a", "#d97706", "#3b82f6", "#8b5cf6", "#0891b2", "#1c1917"
      ]
    },
    {
      id: "cyberpunk",
      name: "Neon Cyberpunk",
      tagline: "Dark · Laser Magenta & Cyber Volt",
      isLight: false,
      radius: 2,
      radiusLarge: 4,
      bg: "#eb0b0614",
      bgCard: "#f50e081a",
      scrim: "#7705020a",
      surface: "#1a0f2e",
      surfaceHover: "#281745",
      border: "#581c87",
      text: "#fdf4ff",
      textMuted: "#c4b5fd",
      textDim: "#7c5ca8",
      accent: "#ff2a85",
      accentText: "#0b0614",
      success: "#00f5d4",
      warning: "#fcee09",
      danger: "#ff3864",
      hyprBorder1: "ff2a85ff",
      hyprBorder2: "fcee09ff",
      hyprInactive: "3b1764aa",
      hyprRounding: 2,
      kittyBg: "#0b0614",
      kittyFg: "#fdf4ff",
      kittyCursor: "#fcee09",
      kittySelBg: "#ff2a85",
      kittySelFg: "#0b0614",
      kittyColors: [
        "#1a0f2e", "#ff3864", "#00f5d4", "#fcee09", "#38bdf8", "#ff2a85", "#00e5ff", "#e9d5ff",
        "#6b4c9a", "#ff6b8b", "#5efce8", "#fff566", "#7dd3fc", "#ff66aa", "#67f0ff", "#ffffff"
      ]
    },
    {
      id: "amber",
      name: "Amber CRT",
      tagline: "Dark · Retro Monochrome Phosphor (0px)",
      isLight: false,
      radius: 0,
      radiusLarge: 0,
      bg: "#f00a0804",
      bgCard: "#fa0c0904",
      scrim: "#80000000",
      surface: "#191306",
      surfaceHover: "#291f0a",
      border: "#664600",
      text: "#ffca58",
      textMuted: "#cc8c1f",
      textDim: "#7a5310",
      accent: "#ffb000",
      accentText: "#0a0804",
      success: "#ffd166",
      warning: "#ff8c00",
      danger: "#ff4d00",
      hyprBorder1: "ffb000ff",
      hyprBorder2: "ff6a00ff",
      hyprInactive: "4d3500aa",
      hyprRounding: 0,
      kittyBg: "#0a0804",
      kittyFg: "#ffb000",
      kittyCursor: "#ffd166",
      kittySelBg: "#ffb000",
      kittySelFg: "#0a0804",
      kittyColors: [
        "#191306", "#ff5500", "#d4a017", "#ffb000", "#cc7a00", "#e68a00", "#f0b429", "#ffca58",
        "#664600", "#ff7733", "#e6b830", "#ffc83d", "#e69500", "#ffa62b", "#ffd166", "#fff0c2"
      ]
    },
    {
      id: "forest",
      name: "Moss & Cedar",
      tagline: "Dark · Deep Pine, Sage & Warm Gold",
      isLight: false,
      radius: 8,
      radiusLarge: 12,
      bg: "#ea101914",
      bgCard: "#f4131d17",
      scrim: "#66070c09",
      surface: "#1a2820",
      surfaceHover: "#23362b",
      border: "#2f4738",
      text: "#e3efe6",
      textMuted: "#9bb5a3",
      textDim: "#5d7766",
      accent: "#6ee7b7",
      accentText: "#0c1912",
      success: "#34d399",
      warning: "#d9a05b",
      danger: "#e06c75",
      hyprBorder1: "6ee7b7ee",
      hyprBorder2: "d9a05bee",
      hyprInactive: "2f4738aa",
      hyprRounding: 10,
      kittyBg: "#101914",
      kittyFg: "#e3efe6",
      kittyCursor: "#6ee7b7",
      kittySelBg: "#23362b",
      kittySelFg: "#e3efe6",
      kittyColors: [
        "#1a2820", "#e06c75", "#6ee7b7", "#d9a05b", "#60a5a8", "#b48ead", "#5eead4", "#cbd8ce",
        "#4d6656", "#f08a93", "#a7f3d0", "#e8be84", "#84c5c7", "#cda8c6", "#99f6e4", "#f0f7f2"
      ]
    },
    {
      id: "gruvbox",
      name: "Retro Gruvbox",
      tagline: "Dark · Warm Espresso & Burnt Orange",
      isLight: false,
      radius: 4,
      radiusLarge: 6,
      bg: "#ee1d2021",
      bgCard: "#f6282828",
      scrim: "#6b141617",
      surface: "#32302f",
      surfaceHover: "#3c3836",
      border: "#504945",
      text: "#ebdbb2",
      textMuted: "#bdae93",
      textDim: "#7c6f64",
      accent: "#fe8019",
      accentText: "#1d2021",
      success: "#b8bb26",
      warning: "#fabd2f",
      danger: "#fb4934",
      hyprBorder1: "fe8019ee",
      hyprBorder2: "fabd2fee",
      hyprInactive: "504945aa",
      hyprRounding: 4,
      kittyBg: "#1d2021",
      kittyFg: "#ebdbb2",
      kittyCursor: "#fe8019",
      kittySelBg: "#504945",
      kittySelFg: "#fbf1c7",
      kittyColors: [
        "#282828", "#cc241d", "#98971a", "#d79921", "#458588", "#b16286", "#689d6a", "#a89984",
        "#928374", "#fb4934", "#b8bb26", "#fabd2f", "#83a598", "#d3869b", "#8ec07c", "#ebdbb2"
      ]
    },
    {
      id: "sakura",
      name: "Sakura Blossom",
      tagline: "Light · Soft Pastel Petal & Plum (Pill)",
      isLight: true,
      radius: 10,
      radiusLarge: 14,
      bg: "#eefdf2f6",
      bgCard: "#fafef5f8",
      scrim: "#453b1c2e",
      surface: "#f6e1ea",
      surfaceHover: "#efd0de",
      border: "#e3b8cb",
      text: "#3b1c2e",
      textMuted: "#7a4a63",
      textDim: "#ab7a93",
      accent: "#db2777",
      accentText: "#ffffff",
      success: "#0d9488",
      warning: "#d97706",
      danger: "#e11d48",
      hyprBorder1: "db2777ee",
      hyprBorder2: "a855f7ee",
      hyprInactive: "e3b8cbbb",
      hyprRounding: 14,
      kittyBg: "#fdf2f6",
      kittyFg: "#3b1c2e",
      kittyCursor: "#db2777",
      kittySelBg: "#f5c2d9",
      kittySelFg: "#3b1c2e",
      kittyColors: [
        "#4a2339", "#e11d48", "#0d9488", "#d97706", "#7c3aed", "#db2777", "#0891b2", "#e3b8cb",
        "#7a4a63", "#f43f5e", "#14b8a6", "#f59e0b", "#8b5cf6", "#ec4899", "#06b6d4", "#3b1c2e"
      ]
    },
    {
      id: "nord",
      name: "Arctic Frost",
      tagline: "Dark · Polar Slate & Glacier Blue",
      isLight: false,
      radius: 6,
      radiusLarge: 10,
      bg: "#ea242933",
      bgCard: "#f42e3440",
      scrim: "#661b1f27",
      surface: "#3b4252",
      surfaceHover: "#434c5e",
      border: "#4c566a",
      text: "#eceff4",
      textMuted: "#d8dee9",
      textDim: "#7b88a1",
      accent: "#88c0d0",
      accentText: "#242933",
      success: "#a3be8c",
      warning: "#ebcb8b",
      danger: "#bf616a",
      hyprBorder1: "88c0d0ee",
      hyprBorder2: "81a1c1ee",
      hyprInactive: "4c566aaa",
      hyprRounding: 8,
      kittyBg: "#2e3440",
      kittyFg: "#eceff4",
      kittyCursor: "#88c0d0",
      kittySelBg: "#4c566a",
      kittySelFg: "#eceff4",
      kittyColors: [
        "#3b4252", "#bf616a", "#a3be8c", "#ebcb8b", "#81a1c1", "#b48ead", "#88c0d0", "#e5e9f0",
        "#4c566a", "#d08770", "#a3be8c", "#ebcb8b", "#81a1c1", "#b48ead", "#8fbcbb", "#eceff4"
      ]
    },
    {
      id: "crimson",
      name: "Blood Moon",
      tagline: "Dark · Obsidian Garnet & Scarlet",
      isLight: false,
      radius: 3,
      radiusLarge: 5,
      bg: "#ee12090b",
      bgCard: "#f7170b0e",
      scrim: "#75080304",
      surface: "#241116",
      surfaceHover: "#33181f",
      border: "#592330",
      text: "#f8e8ea",
      textMuted: "#c2939c",
      textDim: "#7d525b",
      accent: "#ff334b",
      accentText: "#12090b",
      success: "#4ade80",
      warning: "#ff9e3b",
      danger: "#ff1f3d",
      hyprBorder1: "ff334bff",
      hyprBorder2: "ff9e3bff",
      hyprInactive: "4a1d27aa",
      hyprRounding: 3,
      kittyBg: "#12090b",
      kittyFg: "#f8e8ea",
      kittyCursor: "#ff334b",
      kittySelBg: "#592330",
      kittySelFg: "#ffffff",
      kittyColors: [
        "#241116", "#ff334b", "#4ade80", "#ff9e3b", "#f472b6", "#fb7185", "#fda4af", "#e8cdd1",
        "#6e3744", "#ff6678", "#86efac", "#ffb86c", "#f9a8d4", "#fda4af", "#fecdd3", "#fff5f6"
      ]
    },
    {
      id: "brutalist",
      name: "Swiss Brutalist",
      tagline: "Dark · Stark Monochrome B&W (0px)",
      isLight: false,
      radius: 0,
      radiusLarge: 0,
      bg: "#f5000000",
      bgCard: "#ff000000",
      scrim: "#88000000",
      surface: "#121212",
      surfaceHover: "#242424",
      border: "#ffffff",
      text: "#ffffff",
      textMuted: "#b3b3b3",
      textDim: "#666666",
      accent: "#ffffff",
      accentText: "#000000",
      success: "#ffffff",
      warning: "#cccccc",
      danger: "#ff2e2e",
      hyprBorder1: "ffffffff",
      hyprBorder2: "ffffffff",
      hyprInactive: "333333ff",
      hyprRounding: 0,
      kittyBg: "#000000",
      kittyFg: "#ffffff",
      kittyCursor: "#ffffff",
      kittySelBg: "#ffffff",
      kittySelFg: "#000000",
      kittyColors: [
        "#000000", "#ff2e2e", "#cccccc", "#e5e5e5", "#b3b3b3", "#d9d9d9", "#999999", "#e6e6e6",
        "#4d4d4d", "#ff5c5c", "#ffffff", "#ffffff", "#d9d9d9", "#f2f2f2", "#cccccc", "#ffffff"
      ]
    }
  ]

  readonly property var current: {
    for (let i = 0; i < themes.length; i++) {
      if (themes[i].id === currentId) {
        return themes[i];
      }
    }
    return themes[0];
  }

  readonly property int barHeight: 34
  readonly property int radius: current.radius
  readonly property int radiusLarge: current.radiusLarge
  readonly property int spacing: 8
  readonly property int padding: 10
  readonly property int fontSize: 13
  readonly property int fontSizeSmall: 12

  readonly property color bg: current.bg
  readonly property color bgCard: current.bgCard
  readonly property color scrim: current.scrim
  readonly property color surface: current.surface
  readonly property color surfaceHover: current.surfaceHover
  readonly property color border: current.border

  readonly property color text: current.text
  readonly property color textMuted: current.textMuted
  readonly property color textDim: current.textDim

  readonly property color accent: current.accent
  readonly property color accentText: current.accentText
  readonly property color success: current.success
  readonly property color warning: current.warning
  readonly property color danger: current.danger

  function themeById(themeId) {
    for (let i = 0; i < themes.length; i++) {
      if (themes[i].id === themeId) return themes[i];
    }
    return null;
  }

  function buildKittyConfig(t) {
    let lines = [
      "# Generated by Quickshell Theme Switcher (" + t.name + ")",
      "background " + t.kittyBg,
      "foreground " + t.kittyFg,
      "cursor " + t.kittyCursor,
      "cursor_text_color " + t.kittyBg,
      "selection_background " + t.kittySelBg,
      "selection_foreground " + t.kittySelFg,
      "active_border_color " + t.accent,
      "inactive_border_color " + t.border
    ];
    for (let i = 0; i < t.kittyColors.length; i++) {
      lines.push("color" + i + " " + t.kittyColors[i]);
    }
    return lines.join("\n") + "\n";
  }

  function applyExternal(t, saveState) {
    if (!t) return;
    const hyprLua =
      "hl.config({ general = { col = { active_border = { colors = { \"rgba(" + t.hyprBorder1 + ")\", \"rgba(" + t.hyprBorder2 + ")\" }, angle = 45 }, inactive_border = \"rgba(" + t.hyprInactive + ")\" } }, decoration = { rounding = " + t.hyprRounding + " } })";
    const kittyConf = buildKittyConfig(t);
    const colorScheme = t.isLight ? "prefer-light" : "prefer-dark";
    const script =
      "mkdir -p \"$1\"; " +
      (saveState ? "printf '%s\\n' \"$2\" > \"$1/theme\"; " : "") +
      "printf '%s' \"$3\" > \"$1/kitty-theme.conf\"; " +
      "pkill -USR1 -x kitty 2>/dev/null || pkill -USR1 -x .kitty-wrapped 2>/dev/null || true; " +
      "hyprctl eval \"$4\" >/dev/null 2>&1 || true; " +
      "command -v gsettings >/dev/null 2>&1 && gsettings set org.gnome.desktop.interface color-scheme \"$5\" >/dev/null 2>&1 || true";
    Quickshell.execDetached(["sh", "-c", script, "qs-theme", root.stateDir, t.id, kittyConf, hyprLua, colorScheme]);
  }

  function setTheme(themeId) {
    const t = themeById(themeId);
    if (!t) return;
    root.currentId = t.id;
    applyExternal(t, true);
  }

  function nextTheme() {
    let idx = 0;
    for (let i = 0; i < themes.length; i++) {
      if (themes[i].id === root.currentId) {
        idx = i;
        break;
      }
    }
    const next = themes[(idx + 1) % themes.length];
    setTheme(next.id);
  }

  FileView {
    id: themeFile
    path: root.stateDir + "/theme"
    preload: true
    printErrors: false

    onLoaded: {
      const saved = text().trim();
      const t = root.themeById(saved);
      if (t) {
        root.currentId = t.id;
        root.applyExternal(t, false);
      } else {
        root.applyExternal(root.current, false);
      }
    }

    onLoadFailed: {
      root.applyExternal(root.current, false);
    }
  }
}
