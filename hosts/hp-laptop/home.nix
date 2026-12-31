{ inputs, ... }:
{
  imports = [
    ../../modules/home/common.nix
    ../../modules/home/desktop.nix
  ];

  home.file.".config/hypr/host.lua".source = "${inputs.self}/dotfiles/hyprland/hosts/hp-laptop.lua";

  home.stateVersion = "26.05";
}
