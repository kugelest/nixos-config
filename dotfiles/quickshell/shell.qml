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
      launcher.show(0);
    }

    function toggleBookmarks(): void {
      launcher.toggleBookmarks();
    }

    function openBookmarks(): void {
      launcher.show(1);
    }

    function toggleWlan(): void {
      launcher.toggleWlan();
    }

    function openWlan(): void {
      launcher.show(2);
    }

    function toggleBluetooth(): void {
      launcher.toggleBluetooth();
    }

    function openBluetooth(): void {
      launcher.show(3);
    }

    function toggleThemes(): void {
      launcher.toggleThemes();
    }

    function openThemes(): void {
      launcher.show(4);
    }

    function togglePower(): void {
      launcher.togglePower();
    }

    function openPower(): void {
      launcher.show(5);
    }

    function close(): void {
      launcher.hide();
    }
  }

  IpcHandler {
    target: "theme"

    function set(id: string): void {
      Theme.setTheme(id);
    }

    function next(): void {
      Theme.nextTheme();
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
