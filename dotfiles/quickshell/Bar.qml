import QtQuick
import QtQuick.Layouts
import Quickshell

PanelWindow {
  id: root

  property bool launcherOpen: false
  property bool powerMenuOpen: false
  signal toggleLauncher()
  signal togglePowerMenu()

  anchors {
    top: true
    left: true
    right: true
  }

  implicitHeight: Theme.barHeight
  color: Theme.bg

  Item {
    anchors.fill: parent
    anchors.leftMargin: Theme.padding
    anchors.rightMargin: Theme.padding

    Clock {
      id: clockWidget
      anchors.centerIn: parent
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: clockWidget.left
      anchors.rightMargin: Theme.spacing
      anchors.verticalCenter: parent.verticalCenter
      spacing: Theme.spacing

      Rectangle {
        id: launcherButton
        Layout.preferredWidth: launcherLabel.implicitWidth + 16
        Layout.preferredHeight: Theme.barHeight - 10
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radius
        color: {
          if (root.launcherOpen) return Theme.accent;
          if (launcherMouse.containsMouse) return Theme.surfaceHover;
          return Theme.surface;
        }

        Behavior on color {
          ColorAnimation {
            duration: 120
          }
        }

        Text {
          id: launcherLabel
          anchors.centerIn: parent
          text: "Apps"
          color: root.launcherOpen ? Theme.accentText : Theme.text
          font.pixelSize: Theme.fontSizeSmall
          font.weight: Font.Medium
        }

        MouseArea {
          id: launcherMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggleLauncher()
        }
      }

      Workspaces {}

      Rectangle {
        visible: activeWindow.title.length > 0
        Layout.preferredWidth: 1
        Layout.preferredHeight: 14
        Layout.alignment: Qt.AlignVCenter
        color: Theme.border
      }

      ActiveWindow {
        id: activeWindow
        Layout.fillWidth: true
        Layout.minimumWidth: 0
      }
    }

    RowLayout {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Theme.spacing

      Tray {
        barWindow: root
      }

      Volume {}

      Battery {}

      Rectangle {
        id: powerButton
        Layout.preferredWidth: powerLabel.implicitWidth + 16
        Layout.preferredHeight: Theme.barHeight - 10
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.radius
        color: {
          if (root.powerMenuOpen) return Theme.danger;
          if (powerMouse.containsMouse) return Theme.surfaceHover;
          return Theme.surface;
        }

        Behavior on color {
          ColorAnimation {
            duration: 120
          }
        }

        Text {
          id: powerLabel
          anchors.centerIn: parent
          text: "Power"
          color: root.powerMenuOpen ? Theme.accentText : Theme.text
          font.pixelSize: Theme.fontSizeSmall
          font.weight: Font.Medium
        }

        MouseArea {
          id: powerMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.togglePowerMenu()
        }
      }
    }
  }

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: 1
    color: Theme.border
  }
}
