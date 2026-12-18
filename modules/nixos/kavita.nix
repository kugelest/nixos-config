{
  config,
  pkgs,
  ...
}: let
  cfg = config.services.kavita;
  tokenKeyFile = "${cfg.dataDir}/tokenkey";
  booksDir = "${cfg.dataDir}/books";
in {
  # Expose privately to the tailnet after rebuilding with:
  #   sudo tailscale serve --bg http://127.0.0.1:5000
  # (requires MagicDNS + HTTPS certificates enabled in the Tailscale admin console;
  # `tailscale serve --bg` persists across reboots.)
  services.kavita = {
    enable = true;
    inherit tokenKeyFile;
    settings = {
      Port = 5000;
      IpAddresses = "127.0.0.1";
    };
  };

  # Generate Kavita's 512-bit TokenKey once on first start without placing it in the Nix store.
  systemd.services.kavita-token-init = {
    description = "Generate Kavita TokenKey";
    before = [ "kavita.service" ];
    after = [ "systemd-tmpfiles-setup.service" ];
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if [ ! -s "${tokenKeyFile}" ]; then
        install -d -m 0750 -o ${cfg.user} -g ${cfg.user} "${cfg.dataDir}"
        umask 0077
        tmp="$(mktemp)"
        head -c 64 /dev/urandom | base64 --wrap=0 > "$tmp"
        install -m 0400 -o root -g root "$tmp" "${tokenKeyFile}"
        rm -f "$tmp"
      fi
    '';
  };

  systemd.services.kavita = {
    requires = [ "kavita-token-init.service" ];
    after = [ "kavita-token-init.service" ];
  };

  # Library directory writable by members of the kavita group (e.g. stefan via rsync/scp).
  systemd.tmpfiles.rules = [
    "d '${booksDir}' 2770 ${cfg.user} ${cfg.user} - -"
  ];

  users.users.stefan.extraGroups = [ cfg.user ];
}
