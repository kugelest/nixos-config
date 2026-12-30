{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/common.nix
    ../../modules/nixos/desktop.nix
    ../../modules/nixos/tailscale.nix
  ];

  networking.hostName = "nixos";

  system.stateVersion = "26.05";
}
