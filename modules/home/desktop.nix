{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  dotfiles = "${inputs.self}/dotfiles";
in
{
  imports = [
    ./firefox.nix
  ];

  home.packages = with pkgs; [
    dmidecode
    fastfetch
    nixd
    alejandra
    lua-language-server
    quickshell
    qt6.qtdeclarative
    chromium
    opencode
    antigravity-cli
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
    ".config/quickshell" = {
      source = lib.cleanSourceWith {
        src = ../../dotfiles/quickshell;
        filter = path: _type: baseNameOf path != ".qmlls.ini";
      };
      recursive = true;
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
}
