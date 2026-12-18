{ ... }:
{
  programs.git = {
    enable = true;
    settings = {
      user.name = "Stefan Kugele";
      user.email = "stefan.kugele@gmail.com";
      init.defaultBranch = "main";
    };
  };
}
