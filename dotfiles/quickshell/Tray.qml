import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

Rectangle {
  id: root

  required property PanelWindow barWindow

  visible: trayRepeater.count > 0
  implicitWidth: trayRow.implicitWidth + 12
  implicitHeight: Theme.barHeight - 10
  radius: Theme.radius
  color: Theme.surface

  Row {
    id: trayRow
    anchors.centerIn: parent
    spacing: 6

    Repeater {
      id: trayRepeater
      model: SystemTray.items

      Item {
        id: trayEntry
        required property SystemTrayItem modelData

        width: 18
        height: 18

        IconImage {
          anchors.fill: parent
          source: trayEntry.modelData.icon
          mipmap: true
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
          cursorShape: Qt.PointingHandCursor

          onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
              if (trayEntry.modelData.onlyMenu && trayEntry.modelData.hasMenu) {
                const pos = trayEntry.mapToItem(null, 0, trayEntry.height);
                trayEntry.modelData.display(root.barWindow, Math.round(pos.x), Math.round(pos.y));
              } else {
                trayEntry.modelData.activate();
              }
            } else if (mouse.button === Qt.RightButton) {
              if (trayEntry.modelData.hasMenu) {
                const pos = trayEntry.mapToItem(null, 0, trayEntry.height);
                trayEntry.modelData.display(root.barWindow, Math.round(pos.x), Math.round(pos.y));
              }
            } else if (mouse.button === Qt.MiddleButton) {
              trayEntry.modelData.secondaryActivate();
            }
          }
        }
      }
    }
  }
}
