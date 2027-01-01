{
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
    pi-coding-agent
  ];

  home.username = lib.mkDefault "stefan";
  home.homeDirectory = lib.mkDefault "/home/stefan";
}
