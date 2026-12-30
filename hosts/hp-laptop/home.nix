{ ... }:
{
  imports = [
    ../../modules/home/common.nix
    ../../modules/home/desktop.nix
  ];

  home.stateVersion = "26.05";
}
