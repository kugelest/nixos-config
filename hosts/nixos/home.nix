{
  config,
  pkgs,
  inputs,
  lib,
  ...
}: let
  dotfiles = "${inputs.self}/dotfiles";
in {
  home.username = "stefan";
  home.homeDirectory = "/home/stefan";

  home.packages = with pkgs; [
    dmidecode
    unzip
    ripgrep
    fd
    neovim
    fastfetch
    tldr
    htop
    fzf
    nixd
    alejandra
    lua-language-server
    quickshell
    qt6.qtdeclarative
    chromium
    opencode
    wl-clipboard
    wev
  ];

  home.file = {
    ".config/hypr/hyprland.lua" = {
      source = "${dotfiles}/hyprland/hyprland.lua";
    };
    ".config/quickshell" = {
      source = lib.cleanSourceWith {
        src = ../../dotfiles/quickshell;
        filter = path: _type: baseNameOf path != ".qmlls.ini";
      };
      recursive = true;
    };
    ".config/nvim" = {
      source = "${dotfiles}/neovim";
      recursive = true;
    };
    ".config/kitty" = {
      source = "${dotfiles}/kitty";
      recursive = true;
    };
    ".config/opencode/opencode.jsonc" = {
      source = "${dotfiles}/opencode/opencode.jsonc";
    };
  };

  home.sessionVariables = {
    EDITOR = "nvim";
    BROWSER = "firefox";
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "firefox.desktop";
      "application/xhtml+xml" = "firefox.desktop";
      "x-scheme-handler/http" = "firefox.desktop";
      "x-scheme-handler/https" = "firefox.desktop";
      "x-scheme-handler/about" = "firefox.desktop";
      "x-scheme-handler/unknown" = "firefox.desktop";
    };
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  programs.git = {
    enable = true;
    settings = {
      user.name = "Stefan Kugele";
      user.email = "stefan.kugele@gmail.com";
      init.defaultBranch = "main";
    };
  };

  programs.bash = {
    enable = true;
  };

  programs.zoxide = {
    enable = true;
    enableBashIntegration= true;
  };

  services.kdeconnect.enable = true;

  programs.firefox = {
    enable = true;

    languagePacks = ["en-US"];

    policies = {
      # Updates & Background Services
      AppAutoUpdate = false;
      BackgroundAppUpdate = false;

      # Feature Disabling
      DisableBuiltinPDFViewer = true;
      DisableFirefoxStudies = true;
      DisableFirefoxAccounts = true;
      DisableFirefoxScreenshots = true;
      DisableForgetButton = true;
      DisableMasterPasswordCreation = true;
      DisableProfileImport = true;
      DisableProfileRefresh = true;
      DisableSetDesktopBackground = true;
      DisablePocket = true;
      DisableTelemetry = true;
      DisableFormHistory = true;
      DisablePasswordReveal = true;

      # Access Restrictions
      BlockAboutConfig = false;
      BlockAboutProfiles = true;
      BlockAboutSupport = true;

      # UI and Behavior
      DisplayMenuBar = "never";
      DontCheckDefaultBrowser = true;
      HardwareAcceleration = false;
      OfferToSaveLogins = false;
      DefaultDownloadDirectory = "${config.home.homeDirectory}/Downloads";

      # Permissions
      Permissions = {
        Autoplay = {
          Allow = ["https://www.youtube.com"];
        };
      };

      # Extensions
      ExtensionSettings = let
        moz = short: "https://addons.mozilla.org/firefox/downloads/latest/${short}/latest.xpi";
      in {
        "*".installation_mode = "blocked";

        "uBlock0@raymondhill.net" = {
          install_url = moz "ublock-origin";
          installation_mode = "force_installed";
          updates_disabled = true;
        };

        "{6394d080-feb5-4033-97d4-60bdcd7d792b}" = {
          install_url = moz "youtube-tv-spoofer";
          installation_mode = "force_installed";
          updates_disabled = true;
        };
      };

      # Extension configuration
      "3rdparty".Extensions = {
        "uBlock0@raymondhill.net".adminSettings = {
          userSettings = rec {
            uiTheme = "dark";
            uiAccentCustom = true;
            uiAccentCustom0 = "#8300ff";
            # cloudStorageEnabled = mkForce false;

            importedLists = [
              "https:#filters.adtidy.org/extension/ublock/filters/3.txt"
              "https:#github.com/DandelionSprout/adfilt/raw/master/LegitimateURLShortener.txt"
            ];

            externalLists = lib.concatStringsSep "\n" importedLists;
          };

          selectedFilterLists = [
            "CZE-0"
            "adguard-generic"
            "adguard-annoyance"
            "adguard-social"
            "adguard-spyware-url"
            "easylist"
            "easyprivacy"
            "https:#github.com/DandelionSprout/adfilt/raw/master/LegitimateURLShortener.txt"
            "plowe-0"
            "ublock-abuse"
            "ublock-badware"
            "ublock-filters"
            "ublock-privacy"
            "ublock-quick-fixes"
            "ublock-unbreak"
            "urlhaus-1"
          ];
        };
      };
    };

    profiles.default = {
      isDefault = true;
      settings = {
        "browser.translations.enable" = false;
        "layout.css.prefers-color-scheme.content-override" = 0; # 0=dark,1=light,2=system
        "ui.systemUsesDarkTheme" = 1;
      };
      search = {
        force = true;
        default = "ddg";
        privateDefault = "ddg";

        engines = {
          "Nix Packages" = {
            urls = [
              {
                template = "https://search.nixos.org/packages";
                params = [
                  {
                    name = "channel";
                    value = "unstable";
                  }
                  {
                    name = "query";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = ["@np"];
          };

          "Nix Options" = {
            urls = [
              {
                template = "https://search.nixos.org/options";
                params = [
                  {
                    name = "channel";
                    value = "unstable";
                  }
                  {
                    name = "query";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = ["@no"];
          };

          "NixOS Wiki" = {
            urls = [
              {
                template = "https://wiki.nixos.org/w/index.php";
                params = [
                  {
                    name = "search";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = ["@nw"];
          };
        };
      };
    };
  };

  home.stateVersion = "26.05";
}
