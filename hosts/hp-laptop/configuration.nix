{inputs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/common.nix
    ../../modules/nixos/desktop.nix
    "${inputs.hypr-voice-control}/module.nix"
  ];

  networking.hostName = "hp-laptop";

  services.hypr-voice-control.client = {
    enable = true;
    serverUrl = "http://nixos:8000";
  };

  system.stateVersion = "26.05";
}
