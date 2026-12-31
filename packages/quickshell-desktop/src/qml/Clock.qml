import QtQuick
import Quickshell

Rectangle {
  id: root

  property bool showSeconds: false

  implicitWidth: label.implicitWidth + 16
  implicitHeight: Theme.barHeight - 10
  radius: Theme.radius
  color: mouseArea.containsMouse ? Theme.surfaceHover : "transparent"

  Behavior on color {
    ColorAnimation {
      duration: 120
    }
  }

  SystemClock {
    id: clock
    precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
  }

  Text {
    id: label
    anchors.centerIn: parent
    text: Qt.formatDateTime(
      clock.date,
      root.showSeconds ? "ddd dd.MM.  HH:mm:ss" : "ddd dd.MM.  HH:mm"
    )
    color: Theme.text
    font.pixelSize: Theme.fontSize
    font.weight: Font.Medium
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.showSeconds = !root.showSeconds
  }
}
