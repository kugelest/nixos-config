{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  networking.hostName = "hetzner-arm";
  networking.useDHCP = lib.mkDefault true;

  # Optional: static IPv6 on Hetzner Cloud ARM (interface is typically enp1s0).
  # Replace the address below with the /64 subnet assigned in the Hetzner Cloud Console.
  # systemd.network = {
  #   enable = true;
  #   networks."30-wan" = {
  #     matchConfig.Name = "enp1s0";
  #     networkConfig.DHCP = "ipv4";
  #     address = [
  #       "2a01:4f8:aaaa:bbbb::1/64"
  #     ];
  #     routes = [
  #       { Gateway = "fe80::1"; }
  #     ];
  #   };
  # };

  networking.firewall = {
    allowedTCPPorts = [ 22 ];
    trustedInterfaces = [ config.services.tailscale.interfaceName ];
  };

  # Hetzner Cloud ARM (CAX) instances boot via UEFI (unlike legacy BIOS on x86_64).
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Kernel modules and AArch64 (CAX) console specifics.
  boot.initrd.availableKernelModules = [
    "ahci"
    "xhci_pci"
    "virtio_pci"
    "virtio_scsi"
    "sd_mod"
    "sr_mod"
    "ext4"
  ];
  boot.initrd.kernelModules = [ "virtio_gpu" ];
  boot.kernelParams = [ "console=tty" ];

  # Expected GPT/UEFI partition labels created during ISO installation:
  #   /dev/sda1 -> 512MiB FAT32 ESP, label "BOOT"  (mkfs.fat -F 32 -n BOOT /dev/sda1)
  #   /dev/sda2 -> swap,             label "swap"  (mkswap -L swap /dev/sda2)
  #   /dev/sda3 -> rest ext4,        label "nixos" (mkfs.ext4 -L nixos /dev/sda3)
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/BOOT";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  swapDevices = [
    { device = "/dev/disk/by-label/swap"; }
  ];

  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "de";

  environment.systemPackages = with pkgs; [
    vim
    git
  ];

  users.users = {
    root.hashedPassword = "!"; # Disable root login

    stefan = {
      isNormalUser = true;
      description = "stefan";
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICfuKNqZXhUzOLSNLAAfGrVoGHgLOJlUea0YoOFD9YCF"
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKx0AogOnY+zHwwyw/FZyspP7ZggR7XOyJas80ZisTjj"
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCnQJVePop3CAeL3qbbl2a5IoHUj5RXWTRseBbuCZ7U4LOiYCi5rIDW2TlnMeIkVmtMTXLxwHpv09GLIq3sxfJfY5Ex/A5qXqXeGNAwSpX1rMDxkty34AaYdULk38E5Imk7vggGOnDkTn2YkPeW5Njrs0JM1QJbSHkv8XXkuklkpmeXBPJUtOg++rhOXJrkAA8g4BlgEItoyH5sqN9/G+i2B8V4az/UQo2prnsKv/ceCQAN1GMseoCYrhOgOTFvwTR+rgFMHSDzbNrKXbIjX+hh2NYAonqjxTExHWZSkUtQh8tFs2Jof427zFaZuSbTsO51Buf3kn31At3qWpToFCWcffxYOrygUsh4BTm5y0wGnlIaYSCj2ltOerCm/gUF4wIiq/tWQsccuc+oSICPmVYwxwtagmWSnZOw8Svyl9ofSgMw56tqUTPnduNNjsCp8B/heK/QenqycajYtgJL6hE9gF5RZAL8o11r+JaUob5hFVPoGH30INerfsaa2O2JMYc="
      ];
    };
  };

  security.sudo.wheelNeedsPassword = false;

  services.qemuGuest.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  system.stateVersion = "26.05";
}
