import Quickshell
import Quickshell.Io

ShellRoot {
  Launcher {
    id: launcher
    onShownChanged: if (shown) powerMenu.hide()
  }

  PowerMenu {
    id: powerMenu
    onShownChanged: if (shown) launcher.hide()
  }

  Notifications {
    id: notifications
  }

  IpcHandler {
    target: "launcher"

    function toggle(): void {
      launcher.toggle();
    }

    function open(): void {
      launcher.show();
    }

    function close(): void {
      launcher.hide();
    }
  }

  IpcHandler {
    target: "powermenu"

    function toggle(): void {
      powerMenu.toggle();
    }

    function open(): void {
      powerMenu.show();
    }

    function close(): void {
      powerMenu.hide();
    }
  }

  IpcHandler {
    target: "notifications"

    function dismissAll(): void {
      notifications.dismissAll();
    }

    function toggleDnd(): void {
      notifications.toggleDnd();
    }
  }

  Variants {
    model: Quickshell.screens

    Bar {
      required property var modelData
      screen: modelData
      launcherOpen: launcher.shown
      powerMenuOpen: powerMenu.shown
      onToggleLauncher: launcher.toggle()
      onTogglePowerMenu: powerMenu.toggle()
    }
  }
}
