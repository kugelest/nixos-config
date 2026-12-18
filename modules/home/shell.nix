{ pkgs, ... }:
{
  home.packages = with pkgs; [
    ripgrep
    fd
    htop
    fzf
    unzip
    tldr
  ];

  programs.bash = {
    enable = true;
  };

  programs.zoxide = {
    enable = true;
    enableBashIntegration = true;
  };
}
