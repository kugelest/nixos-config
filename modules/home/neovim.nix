{
  inputs,
  pkgs,
  ...
}:
{
  home.packages = [ pkgs.neovim ];

  home.file.".config/nvim" = {
    source = "${inputs.self}/dotfiles/neovim";
    recursive = true;
  };

  home.sessionVariables.EDITOR = "nvim";
}
