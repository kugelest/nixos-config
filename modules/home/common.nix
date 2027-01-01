{
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./git.nix
    ./neovim.nix
    ./shell.nix
  ];

  home.packages = with pkgs; [
    antigravity-cli
    gh
    pi-coding-agent
  ];

  home.file.".pi/agent/models.json".source = "${inputs.self}/dotfiles/pi/models.json";

  home.username = lib.mkDefault "stefan";
  home.homeDirectory = lib.mkDefault "/home/stefan";
}
