{
  imports = [
    ./zsh.nix
    ./bash.nix
    ./git.nix
    ./tmux.nix
    ./alacritty.nix
  ];

  programs.home-manager.enable = true;
}
