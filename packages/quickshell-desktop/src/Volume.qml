import QtQuick
import Quickshell.Services.Pipewire

Rectangle {
  id: root

  readonly property PwNode sink: Pipewire.defaultAudioSink
  readonly property bool ready: sink !== null && sink.ready && sink.audio !== null
  readonly property bool muted: ready ? sink.audio.muted : false
  readonly property int percent: ready ? Math.round(sink.audio.volume * 100) : 0

  visible: ready
  implicitWidth: row.implicitWidth + 14
  implicitHeight: Theme.barHeight - 10
  radius: Theme.radius
  color: mouseArea.containsMouse ? Theme.surfaceHover : Theme.surface

  Behavior on color {
    ColorAnimation {
      duration: 120
    }
  }

  PwObjectTracker {
    objects: [root.sink]
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 6

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: 6
      height: 6
      radius: 3
      color: root.muted ? Theme.textDim : Theme.accent
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.muted ? "MUTE" : ("VOL " + root.percent + "%")
      color: root.muted ? Theme.textMuted : Theme.text
      font.pixelSize: Theme.fontSizeSmall
      font.weight: Font.Medium
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onClicked: {
      if (root.ready) {
        root.sink.audio.muted = !root.sink.audio.muted;
      }
    }

    onWheel: wheel => {
      if (!root.ready) return;
      const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
      root.sink.audio.volume = Math.max(0.0, Math.min(1.0, root.sink.audio.volume + step));
    }
  }
}
