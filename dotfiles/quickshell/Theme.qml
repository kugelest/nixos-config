pragma Singleton

import Quickshell
import QtQuick

Singleton {
  id: root

  readonly property int barHeight: 34
  readonly property int radius: 6
  readonly property int radiusLarge: 10
  readonly property int spacing: 8
  readonly property int padding: 10
  readonly property int fontSize: 13
  readonly property int fontSizeSmall: 12

  readonly property color bg: "#e6111318"
  readonly property color bgCard: "#f2111318"
  readonly property color scrim: "#66000000"
  readonly property color surface: "#1c2029"
  readonly property color surfaceHover: "#262c38"
  readonly property color border: "#2a303d"

  readonly property color text: "#e6edf3"
  readonly property color textMuted: "#8b949e"
  readonly property color textDim: "#525a66"

  readonly property color accent: "#33ccff"
  readonly property color accentText: "#0b0e14"
  readonly property color success: "#00ff99"
  readonly property color warning: "#f5b851"
  readonly property color danger: "#f87171"
}
