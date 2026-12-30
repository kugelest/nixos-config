import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
  id: root

  property bool shown: false
  property int activeTab: 0 // 0 = Apps, 1 = Power
  property int powerIndex: 0
  property string query: ""

  readonly property var powerActions: [
    {
      id: "reload",
      name: "Reload",
      subtitle: "Reload Hyprland & restart Quickshell",
      key: "H",
      accent: Theme.success
    },
    {
      id: "logout",
      name: "Logout",
      subtitle: "Exit Hyprland session",
      key: "L",
      accent: Theme.accent
    },
    {
      id: "suspend",
      name: "Suspend",
      subtitle: "Put system to sleep",
      key: "S",
      accent: Theme.warning
    },
    {
      id: "reboot",
      name: "Reboot",
      subtitle: "Restart the computer",
      key: "R",
      accent: Theme.warning
    },
    {
      id: "shutdown",
      name: "Shutdown",
      subtitle: "Power off the computer",
      key: "P",
      accent: Theme.danger
    }
  ]

  component PowerIcon: Canvas {
    property string iconId: ""
    property color strokeColor: Theme.textMuted

    antialiasing: true
    onStrokeColorChanged: requestPaint()
    onIconIdChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.reset();
      ctx.scale(width / 28, height / 28);
      ctx.strokeStyle = strokeColor;
      ctx.lineWidth = 2.2;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      if (iconId === "reload") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 1.1, Math.PI * 1.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(21.1, 6.4);
        ctx.lineTo(21.1, 10.4);
        ctx.lineTo(17.3, 10.4);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(14, 14, 8, Math.PI * 0.1, Math.PI * 0.85, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(6.9, 21.6);
        ctx.lineTo(6.9, 17.6);
        ctx.lineTo(10.7, 17.6);
        ctx.stroke();
      } else if (iconId === "shutdown") {
        ctx.beginPath();
        ctx.arc(14, 15, 8.5, -Math.PI * 0.25, Math.PI * 1.25, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(14, 4.5);
        ctx.lineTo(14, 13.5);
        ctx.stroke();
      } else if (iconId === "reboot") {
        ctx.beginPath();
        ctx.arc(14, 14, 8.5, Math.PI * 0.2, Math.PI * 1.75, false);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(20, 4);
        ctx.lineTo(20, 8);
        ctx.lineTo(16, 8);
        ctx.stroke();
      } else if (iconId === "suspend") {
        ctx.beginPath();
        ctx.arc(14, 14, 8, 0.24, -1.81, false);
        ctx.arc(18, 10, 7, 3.71, 1.00, true);
        ctx.closePath();
        ctx.stroke();
      } else if (iconId === "logout") {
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

  function focusActiveTab() {
    if (root.activeTab === 0) {
      Qt.callLater(() => searchInput.forceActiveFocus());
    } else {
      Qt.callLater(() => powerKeyTrap.forceActiveFocus());
    }
  }

  function switchTab(tab) {
    root.activeTab = tab === 1 ? 1 : 0;
    if (root.activeTab === 1) {
      root.powerIndex = 0;
    }
    if (root.shown) {
      root.focusActiveTab();
    }
  }

  function show(tab) {
    const targetTab = tab === 1 ? 1 : 0;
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
    root.query = "";
    searchInput.text = "";
    appList.currentIndex = 0;
    root.powerIndex = 0;
    root.activeTab = targetTab;
    root.shown = true;
    root.focusActiveTab();
  }

  function hide() {
    root.shown = false;
  }

  function toggleTab(tab) {
    const targetTab = tab === 1 ? 1 : 0;
    if (root.shown && root.activeTab === targetTab) {
      root.hide();
    } else if (root.shown) {
      root.switchTab(targetTab);
    } else {
      root.show(targetTab);
    }
  }

  function toggle() {
    root.toggleTab(0);
  }

  function togglePower() {
    root.toggleTab(1);
  }

  function moveSelection(delta) {
    const count = root.filteredApps.length;
    if (count === 0) return;
    let next = appList.currentIndex + delta;
    if (next < 0) next = count - 1;
    if (next >= count) next = 0;
    appList.currentIndex = next;
    appList.positionViewAtIndex(next, ListView.Contain);
  }

  function movePowerSelection(delta) {
    const count = root.powerActions.length;
    root.powerIndex = (root.powerIndex + delta + count) % count;
  }

  function runPowerAction(actionId) {
    root.hide();
    if (actionId === "reload") {
      Quickshell.execDetached(["sh", "-c", "hyprctl reload; qs kill; sleep 0.3; exec quickshell"]);
    } else if (actionId === "logout") {
      Hyprland.dispatch("hl.dsp.exit()");
    } else if (actionId === "suspend") {
      Quickshell.execDetached(["systemctl", "suspend"]);
    } else if (actionId === "reboot") {
      Quickshell.execDetached(["systemctl", "reboot"]);
    } else if (actionId === "shutdown") {
      Quickshell.execDetached(["systemctl", "poweroff"]);
    }
  }

  function runSelectedPower() {
    if (root.powerIndex >= 0 && root.powerIndex < root.powerActions.length) {
      root.runPowerAction(root.powerActions[root.powerIndex].id);
    }
  }

  function launch(entry) {
    if (!entry) return;
    root.hide();
    if (entry.runInTerminal && entry.command && entry.command.length > 0) {
      const args = ["kitty", "-e"];
      for (let i = 0; i < entry.command.length; i++) {
        args.push(entry.command[i]);
      }
      if (entry.workingDirectory && entry.workingDirectory.length > 0) {
        Quickshell.execDetached({
          command: args,
          workingDirectory: entry.workingDirectory
        });
      } else {
        Quickshell.execDetached(args);
      }
    } else {
      entry.execute();
    }
  }

  function launchSelected() {
    const apps = root.filteredApps;
    if (apps.length === 0) return;
    const idx = Math.max(0, Math.min(appList.currentIndex, apps.length - 1));
    root.launch(apps[idx]);
  }

  readonly property var filteredApps: {
    const q = root.query.trim().toLowerCase();
    const all = DesktopEntries.applications.values;
    const scored = [];

    for (let i = 0; i < all.length; i++) {
      const app = all[i];
      if (!app || app.noDisplay) continue;

      const name = (app.name || "").toLowerCase();
      const genericName = (app.genericName || "").toLowerCase();
      const comment = (app.comment || "").toLowerCase();
      const id = (app.id || "").toLowerCase();

      if (q.length === 0) {
        scored.push({ app: app, rank: 0, name: name });
        continue;
      }

      let rank = -1;
      if (name.startsWith(q)) {
        rank = 0;
      } else if (name.indexOf(q) !== -1) {
        rank = 1;
      } else if (genericName.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
        rank = 2;
      } else if (comment.indexOf(q) !== -1) {
        rank = 3;
      } else if (app.keywords) {
        for (let k = 0; k < app.keywords.length; k++) {
          if (app.keywords[k].toLowerCase().indexOf(q) !== -1) {
            rank = 3;
            break;
          }
        }
      }

      if (rank !== -1) {
        scored.push({ app: app, rank: rank, name: name });
      }
    }

    scored.sort((a, b) => {
      if (a.rank !== b.rank) return a.rank - b.rank;
      return a.name.localeCompare(b.name);
    });

    const result = [];
    for (let i = 0; i < scored.length; i++) {
      result.push(scored[i].app);
    }
    return result;
  }

  onFilteredAppsChanged: {
    appList.currentIndex = 0;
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
  WlrLayershell.namespace: "quickshell-launcher"

  MouseArea {
    anchors.fill: parent
    onClicked: root.hide()
  }

  Rectangle {
    id: card
    anchors.centerIn: parent
    width: Math.min(520, parent.width - 40)
    height: Math.min(470, parent.height - 80)
    radius: Theme.radiusLarge
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.border

    Keys.onEscapePressed: root.hide()

    // Swallow clicks inside the card so they don't hit the backdrop MouseArea
    MouseArea {
      anchors.fill: parent
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: 12
      spacing: 10

      // Tab bar
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
          Layout.preferredHeight: 32
          Layout.preferredWidth: tabRow.implicitWidth + 8
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: Theme.border

          Row {
            id: tabRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
              model: [
                { label: "Apps", tabIndex: 0 },
                { label: "Power", tabIndex: 1 }
              ]

              delegate: Rectangle {
                id: tabPill
                required property var modelData
                readonly property bool isCurrent: root.activeTab === modelData.tabIndex

                width: tabLabel.implicitWidth + 24
                height: 24
                radius: Theme.radius - 2
                color: {
                  if (isCurrent) return modelData.tabIndex === 1 ? Theme.danger : Theme.accent;
                  if (tabMouse.containsMouse) return Theme.surfaceHover;
                  return "transparent";
                }

                Behavior on color {
                  ColorAnimation {
                    duration: 120
                  }
                }

                Text {
                  id: tabLabel
                  anchors.centerIn: parent
                  text: tabPill.modelData.label
                  color: tabPill.isCurrent ? Theme.accentText : Theme.textMuted
                  font.pixelSize: Theme.fontSizeSmall
                  font.weight: tabPill.isCurrent ? Font.DemiBold : Font.Medium
                }

                MouseArea {
                  id: tabMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.switchTab(tabPill.modelData.tabIndex)
                }
              }
            }
          }
        }

        Item {
          Layout.fillWidth: true
        }

        Text {
          text: "Tab to switch"
          color: Theme.textDim
          font.pixelSize: Theme.fontSizeSmall - 1
        }
      }

      // Apps tab
      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 0
        spacing: 10

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 40
          radius: Theme.radius
          color: Theme.surface
          border.width: 1
          border.color: searchInput.activeFocus ? Theme.accent : Theme.border

          Behavior on border.color {
            ColorAnimation {
              duration: 120
            }
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            Text {
              text: ">"
              color: Theme.accent
              font.pixelSize: Theme.fontSize + 1
              font.bold: true
            }

            Item {
              Layout.fillWidth: true
              Layout.fillHeight: true

              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Search apps..."
                color: Theme.textDim
                font.pixelSize: Theme.fontSize
                visible: searchInput.text.length === 0
              }

              TextInput {
                id: searchInput
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                font.pixelSize: Theme.fontSize
                clip: true

                onTextChanged: root.query = text

                Keys.onEscapePressed: root.hide()
                Keys.onDownPressed: root.moveSelection(1)
                Keys.onUpPressed: root.moveSelection(-1)
                Keys.onTabPressed: root.switchTab(1)
                Keys.onBacktabPressed: root.switchTab(1)
                Keys.onReturnPressed: root.launchSelected()
                Keys.onEnterPressed: root.launchSelected()
                Keys.onPressed: event => {
                  if ((event.modifiers & Qt.ControlModifier) !== 0) {
                    if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
                      root.moveSelection(1);
                      event.accepted = true;
                    } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
                      root.moveSelection(-1);
                      event.accepted = true;
                    }
                  }
                }
              }
            }

            Text {
              text: root.filteredApps.length.toString()
              color: Theme.textDim
              font.pixelSize: Theme.fontSizeSmall
            }
          }
        }

        ListView {
          id: appList
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          spacing: 4
          currentIndex: 0
          highlightFollowsCurrentItem: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.filteredApps

          delegate: Rectangle {
            id: appRow
            required property var modelData
            required property int index

            readonly property bool selected: appList.currentIndex === index
            readonly property string iconSource: modelData.icon
              ? Quickshell.iconPath(modelData.icon, true)
              : ""
            readonly property string subtitle: modelData.genericName || modelData.comment || ""

            width: appList.width
            height: 44
            radius: Theme.radius
            color: {
              if (selected) return Theme.surfaceHover;
              if (rowMouse.containsMouse) return Theme.surface;
              return "transparent";
            }

            Rectangle {
              visible: appRow.selected
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: 3
              height: 22
              radius: 2
              color: Theme.accent
            }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 12
              anchors.rightMargin: 12
              spacing: 10

              Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.radius
                color: appRow.iconSource.length > 0 ? "transparent" : Theme.surface

                IconImage {
                  anchors.fill: parent
                  visible: appRow.iconSource.length > 0
                  source: appRow.iconSource
                  mipmap: true
                }

                Text {
                  anchors.centerIn: parent
                  visible: appRow.iconSource.length === 0
                  text: (appRow.modelData.name || "?").charAt(0).toUpperCase()
                  color: Theme.accent
                  font.pixelSize: Theme.fontSizeSmall
                  font.bold: true
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                  Layout.fillWidth: true
                  text: appRow.modelData.name || appRow.modelData.id
                  color: Theme.text
                  font.pixelSize: Theme.fontSize
                  font.weight: appRow.selected ? Font.DemiBold : Font.Normal
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }

                Text {
                  Layout.fillWidth: true
                  visible: appRow.subtitle.length > 0
                  text: appRow.subtitle
                  color: Theme.textMuted
                  font.pixelSize: Theme.fontSizeSmall - 1
                  elide: Text.ElideRight
                  maximumLineCount: 1
                }
              }
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.launch(appRow.modelData)
            }
          }

          Text {
            anchors.centerIn: parent
            visible: appList.count === 0
            text: "No matching apps"
            color: Theme.textMuted
            font.pixelSize: Theme.fontSize
          }
        }
      }

      // Power tab
      Item {
        id: powerKeyTrap
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.activeTab === 1

        Keys.onEscapePressed: root.hide()
        Keys.onTabPressed: root.switchTab(0)
        Keys.onBacktabPressed: root.switchTab(0)
        Keys.onDownPressed: root.movePowerSelection(1)
        Keys.onUpPressed: root.movePowerSelection(-1)
        Keys.onReturnPressed: root.runSelectedPower()
        Keys.onEnterPressed: root.runSelectedPower()
        Keys.onSpacePressed: root.runSelectedPower()
        Keys.onPressed: event => {
          if ((event.modifiers & Qt.ControlModifier) !== 0) {
            if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
              root.movePowerSelection(1);
              event.accepted = true;
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
              root.movePowerSelection(-1);
              event.accepted = true;
            }
            return;
          }
          if (event.key === Qt.Key_H) {
            root.runPowerAction("reload");
            event.accepted = true;
          } else if (event.key === Qt.Key_L) {
            root.runPowerAction("logout");
            event.accepted = true;
          } else if (event.key === Qt.Key_S) {
            root.runPowerAction("suspend");
            event.accepted = true;
          } else if (event.key === Qt.Key_R) {
            root.runPowerAction("reboot");
            event.accepted = true;
          } else if (event.key === Qt.Key_P) {
            root.runPowerAction("shutdown");
            event.accepted = true;
          }
        }

        ColumnLayout {
          anchors.fill: parent
          spacing: 8

          Repeater {
            model: root.powerActions

            delegate: Rectangle {
              id: powerRow
              required property var modelData
              required property int index

              readonly property bool selected: root.powerIndex === index || powerMouse.containsMouse

              Layout.fillWidth: true
              Layout.fillHeight: true
              radius: Theme.radius
              color: selected ? Theme.surfaceHover : Theme.surface
              border.width: 1
              border.color: selected ? modelData.accent : Theme.border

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

              Rectangle {
                visible: powerRow.selected
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 28
                radius: 2
                color: powerRow.modelData.accent
              }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                  Layout.preferredWidth: 34
                  Layout.preferredHeight: 34
                  Layout.alignment: Qt.AlignVCenter
                  radius: Theme.radius
                  color: Theme.bg

                  PowerIcon {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    iconId: powerRow.modelData.id
                    strokeColor: powerRow.selected ? powerRow.modelData.accent : Theme.textMuted
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                  spacing: 2

                  Text {
                    Layout.fillWidth: true
                    text: powerRow.modelData.name
                    color: powerRow.selected ? Theme.text : Theme.textMuted
                    font.pixelSize: Theme.fontSize
                    font.weight: powerRow.selected ? Font.DemiBold : Font.Medium
                  }

                  Text {
                    Layout.fillWidth: true
                    text: powerRow.modelData.subtitle
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                    maximumLineCount: 1
                  }
                }

                Rectangle {
                  Layout.preferredWidth: 24
                  Layout.preferredHeight: 22
                  Layout.alignment: Qt.AlignVCenter
                  radius: 4
                  color: Theme.bg
                  border.width: 1
                  border.color: powerRow.selected ? powerRow.modelData.accent : Theme.border

                  Text {
                    anchors.centerIn: parent
                    text: powerRow.modelData.key
                    color: powerRow.selected ? powerRow.modelData.accent : Theme.textDim
                    font.pixelSize: Theme.fontSizeSmall - 1
                    font.weight: Font.Bold
                  }
                }
              }

              MouseArea {
                id: powerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.powerIndex = powerRow.index
                onClicked: root.runPowerAction(powerRow.modelData.id)
              }
            }
          }
        }
      }
    }
  }
}
