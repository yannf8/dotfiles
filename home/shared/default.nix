{
  imports = [
    ./zsh.nix
    ./bash.nix
    ./git.nix
    ./tmux.nix
    ./alacritty.nix
    ./fastfetch.nix
    ./clangd.nix
    ./packages.nix
    ./nvim.nix
  ];

  programs.home-manager.enable = true;
}
