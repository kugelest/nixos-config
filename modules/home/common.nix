{ lib, ... }:
{
  imports = [
    ./git.nix
    ./neovim.nix
    ./shell.nix
  ];

  home.username = lib.mkDefault "stefan";
  home.homeDirectory = lib.mkDefault "/home/stefan";
}
