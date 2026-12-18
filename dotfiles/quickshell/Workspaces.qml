import QtQuick
import Quickshell.Hyprland

Item {
  id: root

  implicitWidth: row.implicitWidth
  implicitHeight: Theme.barHeight - 8

  readonly property int workspaceCount: {
    let maxId = 5;
    const list = Hyprland.workspaces.values;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id > maxId && list[i].id <= 10) {
        maxId = list[i].id;
      }
    }
    return maxId;
  }

  function focusWorkspace(wsId) {
    Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
  }

  function stepWorkspace(direction) {
    const target = direction > 0 ? "e+1" : "e-1";
    Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + target + "\" })");
  }

  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: event => {
      if (event.angleDelta.y < 0) {
        root.stepWorkspace(1);
      } else if (event.angleDelta.y > 0) {
        root.stepWorkspace(-1);
      }
    }
  }

  Row {
    id: row
    anchors.verticalCenter: parent.verticalCenter
    spacing: 4

    Repeater {
      model: root.workspaceCount

      Rectangle {
        id: wsButton
        required property int index
        readonly property int wsId: index + 1

        readonly property HyprlandWorkspace ws: {
          const list = Hyprland.workspaces.values;
          for (let i = 0; i < list.length; i++) {
            if (list[i].id === wsButton.wsId) {
              return list[i];
            }
          }
          return null;
        }
        readonly property bool isFocused: ws !== null && ws.focused
        readonly property bool isActive: ws !== null && ws.active
        readonly property bool isOccupied: ws !== null
        readonly property bool isUrgent: ws !== null && ws.urgent

        width: isFocused ? 28 : 24
        height: Theme.barHeight - 10
        radius: Theme.radius
        color: {
          if (isUrgent) return Theme.danger;
          if (isFocused) return Theme.accent;
          if (mouseArea.containsMouse) return Theme.surfaceHover;
          if (isOccupied) return Theme.surface;
          return "transparent";
        }
        border.width: !isFocused && isActive ? 1 : 0
        border.color: Theme.accent

        Behavior on width {
          NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
          }
        }

        Behavior on color {
          ColorAnimation {
            duration: 120
          }
        }

        Text {
          anchors.centerIn: parent
          text: wsButton.wsId.toString()
          color: {
            if (wsButton.isFocused || wsButton.isUrgent) return Theme.accentText;
            if (wsButton.isOccupied) return Theme.text;
            return Theme.textDim;
          }
          font.pixelSize: Theme.fontSizeSmall
          font.bold: wsButton.isFocused || wsButton.isOccupied
        }

        MouseArea {
          id: mouseArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.focusWorkspace(wsButton.wsId)
        }
      }
    }
  }
}
