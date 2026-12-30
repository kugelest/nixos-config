{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/common.nix
    ../../modules/nixos/desktop.nix
    ../../modules/nixos/tailscale.nix
  ];

  networking.hostName = "hp-laptop";

  system.stateVersion = "26.05";
}
