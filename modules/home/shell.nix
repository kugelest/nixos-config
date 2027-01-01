{
  inputs,
  pkgs,
  ...
}: {
  home.packages = with pkgs; [
    ripgrep
    fd
    htop
    fzf
    unzip
    tldr
    tree
  ];

  programs.bash = {
    enable = true;
    initExtra = builtins.readFile "${inputs.self}/dotfiles/bash/bashrc";
  };

  programs.zoxide = {
    enable = true;
    enableBashIntegration = false;
  };
}
