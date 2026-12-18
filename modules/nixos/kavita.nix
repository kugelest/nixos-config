{
  config,
  lib,
  options,
  pkgs,
  ...
}: let
  cfg = config.services.kavita;
  tokenKeyFile = "${cfg.dataDir}/tokenkey";
  booksDir = "${cfg.dataDir}/books";
  hasCredentialsOption = options.services.kavita ? credentials;
in {
  # Expose privately to the tailnet after rebuilding with:
  #   sudo tailscale serve --bg http://127.0.0.1:5000
  # (requires MagicDNS + HTTPS certificates enabled in the Tailscale admin console;
  # `tailscale serve --bg` persists across reboots.)
  services.kavita =
    {
      enable = true;
      # Work around NixOS/nixpkgs#603842 (broken source-built dotnet-stage0-sdk on aarch64-linux)
      # by using Microsoft's prebuilt binary .NET 10 SDK and ASP.NET Core runtime.
      package = pkgs.kavita.override {
        dotnetCorePackages = pkgs.dotnetCorePackages // {
          sdk_10_0 = pkgs.dotnetCorePackages.sdk_10_0-bin;
          aspnetcore_10_0 = pkgs.dotnetCorePackages.aspnetcore_10_0-bin;
        };
      };
      settings =
        {
          Port = 5000;
          IpAddresses = "127.0.0.1";
        }
        // lib.optionalAttrs hasCredentialsOption {
          TokenKey = "@token_key@";
        };
    }
    // (
      if hasCredentialsOption then
        { credentials.token_key = tokenKeyFile; }
      else
        { inherit tokenKeyFile; }
    );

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
