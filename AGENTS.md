# AGENTS.md

Guidance for AI coding agents working in this NixOS + Home Manager flake repository.

## Core Preferences

### 1. Prefer Home Manager Over NixOS Configuration
- Always place user packages, CLI tools, user services, session variables, XDG settings, and application configuration in Home Manager (`modules/home/` or `hosts/<host>/home.nix`) rather than NixOS (`modules/nixos/` or `hosts/<host>/configuration.nix`).
- Only use NixOS configuration when system-level integration is genuinely required:
  - Hardware, kernel, boot, filesystems, and firmware
  - Networking, firewall, and system VPNs (e.g. Tailscale)
  - System users, groups, sudo rules, and SUID wrappers
  - System daemons/services (e.g. Kavita, `fwupd`, `ly`)
  - OS-level compositor/session enablement (e.g. `programs.hyprland.enable`)

### 2. Prefer Native Config Files Integrated via `home.file`
- Prefer writing plain, native upstream configuration files under `dotfiles/<app>/` and linking them with `home.file` instead of translating settings into Nix-DSL abstractions (`programs.<app>.settings`, etc.).
- Follow existing patterns in the repository:
  - Reference dotfiles via `${inputs.self}/dotfiles/...` (see `modules/home/neovim.nix` and `modules/home/desktop.nix`).
  - Use `recursive = true;` when linking directories (e.g. `.config/nvim`, `.config/kitty`, `.config/quickshell`).
  - Use `lib.cleanSourceWith` when specific repo-only files (such as `.qmlls.ini`) should be excluded from the linked directory.
  - Only use Home Manager `programs.<app>` options when native file linking is impractical or when Home Manager's wrapper/policy integration is needed (e.g. `programs.firefox` policies/extensions, `programs.bash` wrapping `builtins.readFile "${inputs.self}/dotfiles/bash/bashrc"`, or minimal `programs.git` settings).

### 3. `server` Is Headless (No GUI)
- The `server` host (`hosts/server/`) is a headless `aarch64-linux` VM (Hetzner Cloud ARM) with **no GUI**, no display manager, and no Wayland/X11 stack.
- **Never** add GUI applications, Wayland/X11 utilities, desktop services, fonts/themes, or graphical dotfiles to `hosts/server/`, `modules/home/common.nix`, or `modules/nixos/common.nix`.
- Keep `modules/home/common.nix` and `modules/nixos/common.nix` strictly CLI/headless-safe and compatible with both `x86_64-linux` and `aarch64-linux`.
- Put shared desktop/GUI configuration in `modules/home/desktop.nix` (and its sub-modules like `modules/home/firefox.nix`) or `modules/nixos/desktop.nix`, and put machine-specific overrides in `hosts/nixos/` or `hosts/hp-laptop/`.

### 4. Never Commit Sensitive Secrets
- This repository must **never** contain sensitive secrets — no API keys, access tokens, passwords, private keys, certificates, or credentials in `.nix` files, `dotfiles/`, or anywhere else in the repo.
- In addition to Git exposure, everything in the flake is copied to the world-readable `/nix/store`. Generate or inject runtime secrets outside the repository and Nix store (see `kavita-token-init` in `modules/nixos/kavita.nix`).
- Always review staged changes before committing to ensure no sensitive secrets are included.

### 5. Always Commit Changes Automatically (Do Not Auto-Push)
- After completing and verifying changes, always stage (`git add`) and commit with a clear, concise message automatically without waiting to be asked.
- Do **not** run `git push` automatically; only push when explicitly requested.
- Verify no sensitive secrets are included before committing.

## Repository Structure

```text
flake.nix              # Flake entrypoint; defines mkHost and nixosConfigurations
alejandra.toml         # Nix formatter config (2-space indentation)
.editorconfig          # General editor defaults (2 spaces, UTF-8, LF)
dotfiles/              # Native upstream config files linked via home.file
  bash/bashrc          # Shared bashrc (used on NixOS and Termux)
  hyprland/            # Hyprland Lua config (hyprland.lua)
  kitty/               # Kitty terminal config
  neovim/              # Neovim Lua config + LSP/plugin files
  opencode/            # OpenCode config
  quickshell/          # Quickshell QML bar/launcher config
hosts/
  nixos/               # Primary x86_64-linux desktop (GUI: Hyprland + Ly)
  hp-laptop/           # x86_64-linux laptop (GUI: Hyprland + Ly)
  server/              # Headless aarch64-linux Hetzner ARM VM (no GUI)
modules/
  home/                # Reusable Home Manager modules (common.nix, desktop.nix, firefox.nix, git.nix, neovim.nix, shell.nix)
  nixos/               # Reusable NixOS modules (common.nix, desktop.nix, tailscale.nix, kavita.nix)
```

## Hosts Overview

| Host | System | Role | GUI | Notes |
| --- | --- | --- | --- | --- |
| `nixos` | `x86_64-linux` | Desktop workstation | Yes | Hyprland (Lua config), Ly, Quickshell, Kitty, Firefox |
| `hp-laptop` | `x86_64-linux` | Laptop | Yes | Same desktop stack as `nixos`; separate hardware config |
| `server` | `aarch64-linux` | Cloud server (Hetzner ARM) | **No** | Headless QEMU guest, Tailscale SSH only, hosts Kavita privately |

- Default user across all hosts is `stefan` (configured via `mkHost` in `flake.nix` and `modules/*/common.nix`).
- Home Manager is integrated as a NixOS module with `home-manager.useGlobalPkgs = true`, `home-manager.useUserPackages = true`, and `home-manager.extraSpecialArgs = { inherit inputs; }`.

## Important Conventions & Guardrails

- **Flake git tracking**: Nix flakes only see files tracked by Git. When adding new files under `dotfiles/`, `modules/`, or `hosts/`, stage them (`git add`) before running any `nix` evaluation or build.
- **Do not touch `stateVersion`**: Never change `system.stateVersion` or `home.stateVersion` (currently `"26.05"`).
- **Do not edit `hardware-configuration.nix`** unless explicitly asked.
- **Do not break remote access on `server`**:
  - `server` disables root password login and relies on **Tailscale SSH** (`services.tailscale.extraSetFlags = [ "--ssh" ]`). Keep `modules/nixos/tailscale.nix` intact and avoid firewall/SSH changes that could lock out access.
  - Self-hosted services on `server` (such as Kavita) bind to `127.0.0.1` and are exposed privately via `tailscale serve` rather than public firewall ports, unless explicitly requested.
  - Partition mounts on `server` use labels (`BOOT`, `swap`, `nixos`); do not modify them unless asked.
- **Keep `dotfiles/bash/bashrc` portable**: It is shared between NixOS and Termux. Guard tool integrations (e.g. `command -v ...`) and Termux-specific behavior rather than assuming NixOS-only paths.
- **Hyprland uses Lua config**: Edit `dotfiles/hyprland/hyprland.lua` (not `hyprland.conf`). Ignore `.orig` backup files unless explicitly asked to inspect or clean them up.
- **Shared defaults**: Use `lib.mkDefault` in shared modules (`modules/*/common.nix`, `modules/nixos/desktop.nix`) when a host may need to override a value.
- **Avoid unsolicited `flake.lock` updates**: Do not run `nix flake update` unless explicitly requested.

## Formatting & Verification

- **Format Nix files** with Alejandra (configured to 2-space indentation in `alejandra.toml`):
  ```bash
  alejandra .
  # or check only:
  alejandra --check .
  ```
- **Verify evaluation** (when `nix` is available in the environment):
  ```bash
  nix flake check
  nix eval .#nixosConfigurations.nixos.config.system.build.toplevel.drvPath
  nix eval .#nixosConfigurations.hp-laptop.config.system.build.toplevel.drvPath
  nix eval .#nixosConfigurations.server.config.system.build.toplevel.drvPath
  ```
- **Apply on a host**:
  ```bash
  sudo nixos-rebuild switch --flake .#<host>
  ```
  where `<host>` is `nixos`, `hp-laptop`, or `server`.
