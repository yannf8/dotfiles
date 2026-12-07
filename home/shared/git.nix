# git and gh from Nix on both machines, so the credential helper below points
# at a gh that exists everywhere (the old .gitconfig used /usr/bin/gh).
{
  programs.git = {
    enable = true;
    settings = {
      core.editor = "nvim";
      init.defaultBranch = "main";
    };

    # Name and email live in an untracked file that install.sh writes, so
    # the repo works for anyone. Included last, so it can override the rest.
    includes = [ { path = "~/.config/git/config.local"; } ];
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
