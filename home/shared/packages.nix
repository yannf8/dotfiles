# CLI tools from Nix on every machine. tmux, git, gh and fastfetch come with
# their programs.* modules; home-manager itself with programs.home-manager.
{ pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;

  # `rebuild`: apply this config. Same word on both machines.
  rebuild = pkgs.writeShellScriptBin "rebuild" (
    if isDarwin then ''
      exec sudo darwin-rebuild switch --flake ~/.config/nix-darwin "$@"
    '' else ''
      exec home-manager switch --flake ~/dotfiles "$@"
    ''
  );
in
{
  home.packages = with pkgs; [
    ripgrep   # tmux prefix g, telescope
    fd        # tmux prefix e / f
    fzf       # vf(), tmux popups
    bat
    rebuild
  ];
}
