import Quickshell
import Quickshell.Io

ShellRoot {
  Launcher {
    id: launcher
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
