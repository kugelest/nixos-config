{
  inputs,
  pkgs,
  ...
}: let
  dotfiles = "${inputs.self}/dotfiles";
in {
  home.username = "stefan";
  home.homeDirectory = "/home/stefan";

  home.packages = with pkgs; [
    ripgrep
    fd
    neovim
    htop
    fzf
    unzip
    tldr
  ];

  home.file = {
    ".config/nvim" = {
      source = "${dotfiles}/neovim";
      recursive = true;
    };
  };

  home.sessionVariables = {
    EDITOR = "nvim";
  };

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
    enableBashIntegration = true;
  };

  home.stateVersion = "26.05";
}
