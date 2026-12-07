# Window-manager keys, shared by sway (home/linux/sway.nix) and AeroSpace
# (dotfiles-macos). Keys are written sway-style, after $mod. Each machine
# maps the action names to its own commands and skips ones it can't do.
{
  directions = { left = "h"; down = "j"; up = "k"; right = "l"; };

  # $mod+1..9,0 switches to workspace 1..10; add Shift to send the window
  workspaces = [ "1" "2" "3" "4" "5" "6" "7" "8" "9" "10" ];

  bindings = {
    "Return" = "terminal";
    "space" = "launcher";
    "Shift+q" = "close";
    "Shift+c" = "reload";
    "b" = "split-horizontal";
    "v" = "split-vertical";
    "s" = "layout-stacking";
    "w" = "layout-tabbed";
    "e" = "layout-toggle-split";
    "f" = "fullscreen";
    "a" = "focus-parent";
    "Shift+space" = "toggle-floating";
    "minus" = "scratchpad-show";
    "Shift+minus" = "scratchpad-move";
    "r" = "mode-resize";
    "Shift+s" = "screenshot-area";
  };
}
