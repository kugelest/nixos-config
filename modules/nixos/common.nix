{lib, ...}: {
  imports = [./tailscale.nix];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "de";

  # Allow unfree packages
  nixpkgs.config.allowUnfree = lib.mkDefault true;

  users.users.stefan = {
    isNormalUser = true;
    description = "stefan";
    extraGroups = ["wheel"];
  };
}
