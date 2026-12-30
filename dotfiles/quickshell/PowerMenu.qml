import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
  id: root

  property bool shown: false
  property int selectedIndex: 0

  readonly property var actions: [
    {
      id: "logout",
      label: "Logout",
      key: "L",
      accent: Theme.accent
    },
    {
      id: "suspend",
      label: "Suspend",
      key: "S",
      accent: Theme.warning
    },
    {
      id: "reboot",
      label: "Reboot",
      key: "R",
      accent: Theme.warning
    },
    {
      id: "shutdown",
      label: "Shutdown",
      key: "P",
      accent: Theme.danger
    }
  ]

  function show() {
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
    root.selectedIndex = 0;
    root.shown = true;
    Qt.callLater(() => keyTrap.forceActiveFocus());
  }

  function hide() {
    root.shown = false;
  }

  function toggle() {
    if (root.shown) {
      root.hide();
    } else {
      root.show();
    }
  }

  function moveSelection(delta) {
    const count = root.actions.length;
    root.selectedIndex = (root.selectedIndex + delta + count) % count;
  }

  function runAction(actionId) {
    root.hide();
    if (actionId === "logout") {
      Hyprland.dispatch("hl.dsp.exit()");
    } else if (actionId === "suspend") {
      Quickshell.execDetached(["systemctl", "suspend"]);
    } else if (actionId === "reboot") {
      Quickshell.execDetached(["systemctl", "reboot"]);
    } else if (actionId === "shutdown") {
      Quickshell.execDetached(["systemctl", "poweroff"]);
    }
  }

  function runSelected() {
    if (root.selectedIndex >= 0 && root.selectedIndex < root.actions.length) {
      root.runAction(root.actions[root.selectedIndex].id);
    }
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
  WlrLayershell.namespace: "quickshell-powermenu"

  MouseArea {
    anchors.fill: parent
    onClicked: root.hide()
  }

  Rectangle {
    id: card
    anchors.centerIn: parent
    width: Math.min(520, parent.width - 40)
    height: cardLayout.implicitHeight + 28
    radius: Theme.radiusLarge
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.border

    // Swallow clicks inside the card so they don't hit the backdrop MouseArea
    MouseArea {
      anchors.fill: parent
    }

    Item {
      id: keyTrap
      focus: true

      Keys.onEscapePressed: root.hide()
      Keys.onLeftPressed: root.moveSelection(-1)
      Keys.onRightPressed: root.moveSelection(1)
      Keys.onBacktabPressed: root.moveSelection(-1)
      Keys.onTabPressed: root.moveSelection(1)
      Keys.onReturnPressed: root.runSelected()
      Keys.onEnterPressed: root.runSelected()
      Keys.onSpacePressed: root.runSelected()
      Keys.onPressed: event => {
        if (event.key === Qt.Key_L) {
          root.runAction("logout");
          event.accepted = true;
        } else if (event.key === Qt.Key_S) {
          root.runAction("suspend");
          event.accepted = true;
        } else if (event.key === Qt.Key_R) {
          root.runAction("reboot");
          event.accepted = true;
        } else if (event.key === Qt.Key_P) {
          root.runAction("shutdown");
          event.accepted = true;
        }
      }
    }

    ColumnLayout {
      id: cardLayout
      anchors.fill: parent
      anchors.margins: 14
      spacing: 12

      RowLayout {
        Layout.fillWidth: true

        Text {
          text: "Power"
          color: Theme.text
          font.pixelSize: Theme.fontSize + 1
          font.weight: Font.DemiBold
        }

        Item {
          Layout.fillWidth: true
        }

        Text {
          text: "Esc to cancel"
          color: Theme.textDim
          font.pixelSize: Theme.fontSizeSmall - 1
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Repeater {
          model: root.actions

          delegate: Rectangle {
            id: tile
            required property var modelData
            required property int index

            readonly property bool active: root.selectedIndex === index || tileMouse.containsMouse

            Layout.fillWidth: true
            Layout.preferredHeight: 112
            radius: Theme.radius
            color: active ? Theme.surfaceHover : Theme.surface
            border.width: 1
            border.color: active ? modelData.accent : Theme.border

            Behavior on color {
              ColorAnimation {
                duration: 120
              }
            }

            Behavior on border.color {
              ColorAnimation {
                duration: 120
              }
            }

            ColumnLayout {
              anchors.centerIn: parent
              spacing: 10

              Canvas {
                id: iconCanvas
                Layout.alignment: Qt.AlignHCenter
                width: 28
                height: 28
                antialiasing: true

                property color strokeColor: tile.active ? tile.modelData.accent : Theme.textMuted
                onStrokeColorChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                  const ctx = getContext("2d");
                  ctx.reset();
                  ctx.strokeStyle = strokeColor;
                  ctx.lineWidth = 2;
                  ctx.lineCap = "round";
                  ctx.lineJoin = "round";

                  const id = tile.modelData.id;
                  if (id === "shutdown") {
                    ctx.beginPath();
                    ctx.arc(14, 15, 8.5, -Math.PI * 0.25, Math.PI * 1.25, false);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.moveTo(14, 4.5);
                    ctx.lineTo(14, 13.5);
                    ctx.stroke();
                  } else if (id === "reboot") {
                    ctx.beginPath();
                    ctx.arc(14, 14, 8.5, Math.PI * 0.2, Math.PI * 1.75, false);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.moveTo(20, 4);
                    ctx.lineTo(20, 8);
                    ctx.lineTo(16, 8);
                    ctx.stroke();
                  } else if (id === "suspend") {
                    ctx.beginPath();
                    ctx.arc(14, 14, 8, 0.24, -1.81, false);
                    ctx.arc(18, 10, 7, 3.71, 1.00, true);
                    ctx.closePath();
                    ctx.stroke();
                  } else if (id === "logout") {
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

              Text {
                Layout.alignment: Qt.AlignHCenter
                text: tile.modelData.label
                color: tile.active ? Theme.text : Theme.textMuted
                font.pixelSize: Theme.fontSize
                font.weight: tile.active ? Font.DemiBold : Font.Medium
              }

              Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 20
                height: 18
                radius: 4
                color: Theme.bg
                border.width: 1
                border.color: tile.active ? tile.modelData.accent : Theme.border

                Text {
                  anchors.centerIn: parent
                  text: tile.modelData.key
                  color: tile.active ? tile.modelData.accent : Theme.textDim
                  font.pixelSize: Theme.fontSizeSmall - 2
                  font.weight: Font.Bold
                }
              }
            }

            MouseArea {
              id: tileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: root.selectedIndex = tile.index
              onClicked: root.runAction(tile.modelData.id)
            }
          }
        }
      }
    }
  }
}
