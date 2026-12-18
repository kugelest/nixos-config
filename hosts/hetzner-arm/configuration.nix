{
  lib,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ../../modules/nixos/common.nix
    ../../modules/nixos/tailscale.nix
    ../../modules/nixos/kavita.nix
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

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

  environment.systemPackages = with pkgs; [
    vim
    git
  ];

  users.users.root.hashedPassword = "!"; # Disable root login

  security.sudo.wheelNeedsPassword = false;

  services.qemuGuest.enable = true;

  services.tailscale.extraSetFlags = [ "--ssh" ];

  system.stateVersion = "26.05";
}
