# Tools this config itself relies on, plus `rebuild`. Everyday CLI tools are
# in cli.nix. tmux, git, gh and fastfetch come with their programs.* modules;
# home-manager itself with programs.home-manager.
{ pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;

  # `rebuild`: apply this config after editing it. Same word on both
  # machines. --impure lets the flake see $USER; the Linux target
  # (x86_64-linux-desktop etc.) is the one install.sh picked.
  rebuild = pkgs.writeShellScriptBin "rebuild" (''
    DOTFILES=''${DOTFILES:-$HOME/dotfiles}
  '' + (if isDarwin then ''
    exec sudo darwin-rebuild switch --impure --flake "$DOTFILES#mac" "$@"
  '' else ''
    target_file=~/.config/dotfiles/target
    if [ ! -f "$target_file" ]; then
      echo "rebuild: $target_file is missing; run install.sh first" >&2
      exit 1
    fi
    exec home-manager switch --impure --flake "$DOTFILES#$(cat "$target_file")" "$@"
  ''));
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
