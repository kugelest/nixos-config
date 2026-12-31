import QtQuick
import Quickshell.Hyprland

Item {
  id: root

  implicitHeight: Theme.barHeight - 8
  implicitWidth: titleText.implicitWidth

  readonly property string title: Hyprland.activeToplevel?.title ?? ""

  Text {
    id: titleText
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter

    text: root.title
    color: Theme.textMuted
    font.pixelSize: Theme.fontSize
    elide: Text.ElideRight
    maximumLineCount: 1
  }
}
