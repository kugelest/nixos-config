import Quickshell
import Quickshell.Io

ShellRoot {
  Launcher {
    id: launcher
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
      onToggleLauncher: launcher.toggle()
    }
  }
}
