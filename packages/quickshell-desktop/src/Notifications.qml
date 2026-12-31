import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
  id: root

  property bool dnd: false
  readonly property int defaultTimeoutMs: 5000

  function focusedScreen() {
    const focused = Hyprland.focusedMonitor;
    if (focused) {
      const screens = Quickshell.screens;
      for (let i = 0; i < screens.length; i++) {
        if (screens[i].name === focused.name) {
          return screens[i];
        }
      }
    }
    return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
  }

  function dismissAll() {
    const list = server.trackedNotifications.values.slice();
    for (let i = 0; i < list.length; i++) {
      list[i].dismiss();
    }
  }

  function toggleDnd() {
    root.dnd = !root.dnd;
  }

  NotificationServer {
    id: server

    keepOnReload: true
    bodySupported: true
    bodyMarkupSupported: false
    actionsSupported: true
    imageSupported: true

    onNotification: notification => {
      if (root.dnd && notification.urgency !== NotificationUrgency.Critical) {
        notification.dismiss();
        return;
      }

      const targetScreen = root.focusedScreen();
      if (targetScreen) {
        popup.screen = targetScreen;
      }

      notification.tracked = true;
    }
  }

  PanelWindow {
    id: popup

    readonly property int maxHeight: screen ? Math.max(120, screen.height - Theme.barHeight - 24) : 600

    visible: server.trackedNotifications.values.length > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      right: true
    }

    margins {
      top: Theme.barHeight + 10
      right: 10
    }

    implicitWidth: 340
    implicitHeight: Math.max(1, Math.min(contentColumn.implicitHeight, popup.maxHeight))

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-notifications"

    Flickable {
      id: flickable
      anchors.fill: parent
      contentWidth: width
      contentHeight: contentColumn.implicitHeight
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      ColumnLayout {
        id: contentColumn
        width: flickable.width
        spacing: Theme.spacing

        Repeater {
          model: server.trackedNotifications

          delegate: Rectangle {
            id: card
            required property Notification modelData

            readonly property Notification notif: modelData
            readonly property bool isCritical: notif.urgency === NotificationUrgency.Critical
            readonly property bool isLow: notif.urgency === NotificationUrgency.Low
            readonly property color urgencyColor: {
              if (isCritical) return Theme.danger;
              if (isLow) return Theme.textDim;
              return Theme.accent;
            }
            readonly property string iconSource: {
              if (notif.image && notif.image.length > 0) {
                return notif.image.startsWith("/") ? ("file://" + notif.image) : notif.image;
              }
              if (notif.appIcon && notif.appIcon.length > 0) {
                if (notif.appIcon.startsWith("image:") || notif.appIcon.startsWith("file:")) {
                  return notif.appIcon;
                }
                if (notif.appIcon.startsWith("/")) {
                  return "file://" + notif.appIcon;
                }
                return Quickshell.iconPath(notif.appIcon, true);
              }
              return "";
            }
            readonly property var visibleActions: {
              const result = [];
              const list = notif.actions || [];
              for (let i = 0; i < list.length; i++) {
                const action = list[i];
                if (action && action.text && action.text.length > 0) {
                  result.push(action);
                }
              }
              return result;
            }
            readonly property var defaultAction: {
              const list = notif.actions || [];
              for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].identifier === "default") {
                  return list[i];
                }
              }
              return null;
            }
            readonly property bool shouldExpire: !isCritical && notif.expireTimeout !== 0
            readonly property int timeoutMs: {
              const raw = notif.expireTimeout;
              if (raw < 0) return root.defaultTimeoutMs;
              if (raw === 0) return 0;
              return raw < 100 ? Math.round(raw * 1000) : Math.round(raw);
            }

            Layout.fillWidth: true
            implicitHeight: cardContent.implicitHeight + 20
            radius: Theme.radiusLarge
            color: Theme.bgCard
            border.width: 1
            border.color: isCritical ? Theme.danger : Theme.border

            HoverHandler {
              id: cardHover
            }

            Timer {
              id: expireTimer
              interval: Math.max(1000, card.timeoutMs)
              running: card.shouldExpire && !cardHover.hovered
              repeat: false
              onTriggered: card.notif.expire()
            }

            Connections {
              target: card.notif
              function onSummaryChanged() {
                if (card.shouldExpire && !cardHover.hovered) expireTimer.restart();
              }
              function onBodyChanged() {
                if (card.shouldExpire && !cardHover.hovered) expireTimer.restart();
              }
            }

            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: mouse => {
                if (mouse.button === Qt.LeftButton && card.defaultAction) {
                  card.defaultAction.invoke();
                } else {
                  card.notif.dismiss();
                }
              }
            }

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.leftMargin: 6
              anchors.topMargin: 10
              anchors.bottomMargin: 10
              width: 3
              radius: 2
              color: card.urgencyColor
            }

            ColumnLayout {
              id: cardContent
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.topMargin: 10
              anchors.leftMargin: 16
              anchors.rightMargin: 12
              spacing: 6

              RowLayout {
                Layout.fillWidth: true
                spacing: 8

                IconImage {
                  visible: card.iconSource.length > 0
                  Layout.preferredWidth: 18
                  Layout.preferredHeight: 18
                  Layout.alignment: Qt.AlignVCenter
                  source: card.iconSource
                  mipmap: true
                }

                Text {
                  Layout.fillWidth: true
                  text: card.notif.appName || "Notification"
                  color: Theme.textMuted
                  font.pixelSize: Theme.fontSizeSmall - 1
                  font.weight: Font.Medium
                  elide: Text.ElideRight
                  maximumLineCount: 1
                  textFormat: Text.PlainText
                }

                Rectangle {
                  Layout.preferredWidth: 20
                  Layout.preferredHeight: 20
                  radius: Theme.radius
                  color: closeMouse.containsMouse ? Theme.surfaceHover : "transparent"

                  Text {
                    anchors.centerIn: parent
                    text: "x"
                    color: closeMouse.containsMouse ? Theme.text : Theme.textMuted
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                  }

                  MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.notif.dismiss()
                  }
                }
              }

              Text {
                Layout.fillWidth: true
                visible: text.length > 0
                text: card.notif.summary
                color: Theme.text
                font.pixelSize: Theme.fontSize
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                textFormat: Text.PlainText
              }

              Text {
                Layout.fillWidth: true
                visible: text.length > 0
                text: card.notif.body
                color: Theme.textMuted
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
                textFormat: Text.PlainText
              }

              Flow {
                Layout.fillWidth: true
                visible: card.visibleActions.length > 0
                spacing: 6

                Repeater {
                  model: card.visibleActions

                  delegate: Rectangle {
                    id: actionButton
                    required property NotificationAction modelData

                    implicitWidth: actionLabel.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radius
                    color: actionMouse.containsMouse ? Theme.surfaceHover : Theme.surface
                    border.width: 1
                    border.color: Theme.border

                    Text {
                      id: actionLabel
                      anchors.centerIn: parent
                      text: actionButton.modelData.text
                      color: Theme.text
                      font.pixelSize: Theme.fontSizeSmall - 1
                      font.weight: Font.Medium
                      textFormat: Text.PlainText
                    }

                    MouseArea {
                      id: actionMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: actionButton.modelData.invoke()
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
