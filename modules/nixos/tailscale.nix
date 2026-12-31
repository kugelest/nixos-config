{
  config,
  lib,
  ...
}: {
  services.tailscale = {
    enable = true;
    openFirewall = true;
    extraSetFlags = lib.mkDefault ["--ssh"];
  };

  networking.firewall.trustedInterfaces = [config.services.tailscale.interfaceName];
}
