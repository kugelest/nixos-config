import QtQuick
import Quickshell.Services.UPower

Rectangle {
  id: root

  readonly property UPowerDevice device: UPower.displayDevice
  readonly property bool hasBattery: device.ready && device.isLaptopBattery
  readonly property int percent: hasBattery ? Math.round(device.percentage * 100) : 0
  readonly property bool charging: hasBattery && (
    device.state === UPowerDeviceState.Charging
    || device.state === UPowerDeviceState.PendingCharge
  )
  readonly property bool full: hasBattery && device.state === UPowerDeviceState.FullyCharged
  readonly property bool low: hasBattery && !charging && percent <= 20

  visible: hasBattery
  implicitWidth: row.implicitWidth + 14
  implicitHeight: Theme.barHeight - 10
  radius: Theme.radius
  color: Theme.surface

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 6

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: 6
      height: 6
      radius: 3
      color: {
        if (root.charging || root.full) return Theme.success;
        if (root.low) return Theme.danger;
        return Theme.accent;
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: (root.charging ? "CHG " : "BAT ") + root.percent + "%"
      color: root.low ? Theme.danger : Theme.text
      font.pixelSize: Theme.fontSizeSmall
      font.weight: Font.Medium
    }
  }
}
