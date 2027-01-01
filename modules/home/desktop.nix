{
  inputs,
  pkgs,
  ...
}: let
  dotfiles = "${inputs.self}/dotfiles";
  quickshell-desktop = pkgs.callPackage ../../packages/quickshell-desktop {};
  voxtype = pkgs.voxtype.override {
    vulkanSupport = true;
  };
  pi-voice-python = pkgs.python3.withPackages (ps: [
    ps.webrtcvad
  ]);
  lmstudio-wayland = pkgs.symlinkJoin {
    name = "lmstudio-${pkgs.lmstudio.version}";
    paths = [pkgs.lmstudio];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      rm "$out/bin/lm-studio"
      makeWrapper "${pkgs.lmstudio}/bin/lm-studio" "$out/bin/lm-studio" \
        --add-flags "--ozone-platform=wayland" \
        --add-flags "--enable-features=WaylandWindowDecorations"
    '';
  };
  lmstudio-load-laya = pkgs.writeShellScript "lmstudio-load-laya" ''
    set -euo pipefail
    lms="${lmstudio-wayland}/bin/lms"
    jq="${pkgs.jq}/bin/jq"

    ready=0
    for ((i = 0; i < 60; i++)); do
      if "$lms" daemon status --json 2>/dev/null | "$jq" -e '.status == "running"' >/dev/null 2>&1; then
        ready=1
        break
      fi
      ${pkgs.coreutils}/bin/sleep 1
    done

    if [[ "$ready" -ne 1 ]]; then
      echo "lmstudio-load-laya: LM Studio daemon did not become ready in time" >&2
      exit 1
    fi

    if ! "$lms" server status --json 2>/dev/null | "$jq" -e '.running == true' >/dev/null 2>&1; then
      "$lms" server start
    fi

    if "$lms" ls --json | "$jq" -e 'any(.[]; .modelKey == "laya")' >/dev/null; then
      if ! "$lms" ps --json | "$jq" -e 'any(.[]; .identifier == "laya")' >/dev/null; then
        "$lms" load laya --identifier laya -y
      fi
    fi
  '';
in {
  imports = [
    ./firefox.nix
  ];

  home.packages = with pkgs; [
    dmidecode
    fastfetch
    nixd
    alejandra
    lua-language-server
    quickshell-desktop
    qt6.qtdeclarative
    chromium
    lmstudio-wayland
    opencode
    wl-clipboard
    wtype
    voxtype
    whisper-cpp-vulkan
    wev
    brightnessctl
    playerctl
    pavucontrol
    libnotify
    networkmanagerapplet
    wifitui
    bluetui
    inter
    noto-fonts
    noto-fonts-color-emoji
    nerd-fonts.jetbrains-mono
  ];

  fonts.fontconfig.enable = true;

  xdg.desktopEntries = {
    wifitui = {
      name = "Wi-Fi";
      genericName = "Wi-Fi Manager";
      comment = "Scan and connect to Wi-Fi networks";
      exec = "wifitui";
      icon = "network-wireless";
      terminal = true;
      categories = [
        "Network"
        "Settings"
      ];
      settings = {
        Keywords = "wifi;wlan;network;wireless;";
      };
    };

    bluetui = {
      name = "Bluetooth";
      genericName = "Bluetooth Manager";
      comment = "Scan, pair, and connect Bluetooth devices";
      exec = "bluetui";
      icon = "bluetooth";
      terminal = true;
      categories = [
        "Network"
        "Settings"
      ];
      settings = {
        Keywords = "bluetooth;bt;audio;wireless;";
      };
    };
  };

  home.file = {
    ".config/hypr/hyprland.lua" = {
      source = "${dotfiles}/hyprland/hyprland.lua";
    };
    ".config/kitty" = {
      source = "${dotfiles}/kitty";
      recursive = true;
    };
    ".config/opencode/opencode.jsonc" = {
      source = "${dotfiles}/opencode/opencode.jsonc";
    };
    ".pi/agent/extensions/hypr-laya.ts" = {
      source = "${dotfiles}/pi/extensions/hypr-laya.ts";
    };
    ".config/voxtype/config.toml" = {
      source = "${dotfiles}/voxtype/config.toml";
    };
    ".config/fontconfig/fonts.conf" = {
      source = "${dotfiles}/fontconfig/fonts.conf";
    };
  };

  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    font-name = "Inter 11";
    document-font-name = "Inter 11";
    monospace-font-name = "JetBrainsMono Nerd Font 10";
    font-antialiasing = "rgba";
    font-hinting = "slight";
    font-rgba-order = "rgb";
  };

  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    FREETYPE_PROPERTIES = "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0";
  };

  systemd.user.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    FREETYPE_PROPERTIES = "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0";
  };

  systemd.user.startServices = "sd-switch";

  systemd.user.services.quickshell = {
    Unit = {
      Description = "Quickshell desktop shell";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${quickshell-desktop}/bin/quickshell";
      KillMode = "process";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };

  systemd.user.services.voxtype = {
    Unit = {
      Description = "Voxtype voice-to-text daemon";
      PartOf = ["graphical-session.target"];
      After = [
        "graphical-session.target"
        "pipewire.service"
      ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${voxtype}/bin/voxtype";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };

  systemd.user.services.whisper-server = {
    Unit = {
      Description = "Whisper.cpp Vulkan HTTP transcription server";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      ConditionPathExists = "%h/.local/share/voxtype/models/ggml-base.bin";
    };
    Service = {
      ExecStart = "${pkgs.whisper-cpp-vulkan}/bin/whisper-server --host 127.0.0.1 --port 8178 --language en --threads 8 -m %h/.local/share/voxtype/models/ggml-base.bin";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };

  systemd.user.services.lmstudio = {
    Unit = {
      Description = "LM Studio background service with Laya preloaded";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      ConditionPathExists = "%h/.lmstudio";
    };
    Service = {
      ExecStart = "${lmstudio-wayland}/bin/lm-studio --run-as-service";
      ExecStartPost = "${lmstudio-load-laya}";
      ExecStop = "-${lmstudio-wayland}/bin/lms unload --all";
      TimeoutStartSec = 120;
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };

  systemd.user.services.pi-voice = {
    Unit = {
      Description = "Always-listening voice daemon for Pi RPC";
      PartOf = ["graphical-session.target"];
      After = [
        "graphical-session.target"
        "pipewire.service"
        "wireplumber.service"
        "whisper-server.service"
        "lmstudio.service"
      ];
      Wants = [
        "pipewire.service"
        "wireplumber.service"
        "whisper-server.service"
        "lmstudio.service"
      ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      ConditionPathExists = "%h/.local/share/voxtype/models/ggml-base.bin";
    };
    Service = {
      ExecStart = "${pi-voice-python}/bin/python3 ${dotfiles}/pi/voice-daemon.py";
      Environment = ["PYTHONUNBUFFERED=1"];
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = ["graphical-session.target"];
    };
  };
}
