{
  inputs,
  pkgs,
  ...
}: let
  dotfiles = "${inputs.self}/dotfiles";
  quickshell-desktop = pkgs.callPackage ../../packages/quickshell-desktop {};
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
    lmstudio
    opencode
    wl-clipboard
    wev
    brightnessctl
    playerctl
    libnotify
    networkmanagerapplet
    wifitui
    bluetui
  ];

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
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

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
}
