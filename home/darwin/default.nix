# Mac-only home-manager bits, on top of homeModules.default
{ pkgs, ... }:
{
  home.stateVersion = "25.11";

  programs.zsh = {
    profileExtra = ''
      eval "$(/opt/homebrew/bin/brew shellenv zsh)"
      source ~/.orbstack/shell/init.zsh 2>/dev/null || :
    '';

    shellAliases.ls = "ls -G";   # BSD ls: -G is colour
  };

  # Alacritty sets TERM=alacritty. macOS's zsh looks that up when it starts,
  # before any startup file adds Nix's terminfo folders to the search path,
  # so it fails ("can't find terminal definition") and Backspace and other
  # line-editing keys stop working. ~/.terminfo is always searched first.
  home.file.".terminfo".source = "${pkgs.alacritty.terminfo}/share/terminfo";

  home.packages = [
    # `rainbowpls`: the RainbowPls GIF with a rainbow clock, run with Nix's
    # Python rather than the system's
    (pkgs.writeScriptBin "rainbowpls" (builtins.replaceStrings
      [ "#!/usr/bin/env python3" ] [ "#!${pkgs.python3}/bin/python3" ]
      (builtins.readFile ./scripts/rainbowpls.py)))

    # `metric-x`: the fake mission-control dashboard
    pkgs.metric-x

    # clangd for nvim: the Command Line Tools ship one, but not on PATH
    (pkgs.writeShellScriptBin "clangd" ''exec xcrun clangd "$@"'')
  ];
}
