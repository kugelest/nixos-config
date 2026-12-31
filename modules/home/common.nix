{ lib, pkgs, ... }:
{
  imports = [
    ./git.nix
    ./neovim.nix
    ./shell.nix
  ];

  home.packages = [ pkgs.antigravity-cli ];

  home.username = lib.mkDefault "stefan";
  home.homeDirectory = lib.mkDefault "/home/stefan";
}
