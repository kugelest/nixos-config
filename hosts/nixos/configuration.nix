{inputs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/common.nix
    ../../modules/nixos/desktop.nix
    "${inputs.hypr-voice-control}/module.nix"
  ];

  networking.hostName = "nixos";

  services.hypr-voice-control.server = {
    enable = true;
    host = "0.0.0.0";
  };

  system.stateVersion = "26.05";
}
