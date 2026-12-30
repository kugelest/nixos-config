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
    wl-clipboard
    wev
    brightnessctl
    playerctl
  ];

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

  services.kdeconnect.enable = true;
}
