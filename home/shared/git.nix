# git and gh from Nix on both machines, so the credential helper below points
# at a gh that exists everywhere (the old .gitconfig used /usr/bin/gh).
{
  programs.git = {
    enable = true;
    settings = {
      user.name = "Yann Fiedler";
      user.email = "167409437+yannf8@users.noreply.github.com";
      core.editor = "nvim";
      init.defaultBranch = "main";
    };
  };

  # GitHub sign-in for git over https. The token stays in gh's own
  # ~/.config/gh/hosts.yml, which home-manager doesn't touch.
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;   # github.com and gist.github.com
    settings = {
      git_protocol = "https";
      prompt = "enabled";
      aliases.co = "pr checkout";
    };
  };
}
