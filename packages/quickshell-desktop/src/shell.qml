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
      launcher.showTab("apps");
    }

    function toggleBookmarks(): void {
      launcher.toggleBookmarks();
    }

    function openBookmarks(): void {
      launcher.showTab("bookmarks");
    }

    function toggleThemes(): void {
      launcher.toggleThemes();
    }

    function openThemes(): void {
      launcher.showTab("themes");
    }

    function togglePower(): void {
      launcher.togglePower();
    }

    function openPower(): void {
      launcher.showTab("power");
    }

    function toggleTab(id: string): void {
      launcher.toggleTabById(id);
    }

    function openTab(id: string): void {
      launcher.showTab(id);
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
