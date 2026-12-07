# The Mac (nix-darwin): system settings, Homebrew casks and AeroSpace.
{ lib, pkgs, user, ... }:
let
  mod = "ctrl";   # Sway's $mod: ⌃ Control for all AeroSpace bindings; ⌥ Option is left for tmux/nvim

  # The keybinding table shared with sway, so both machines keep the same keys
  keys = import ../../home/keys.nix;

  determinateNix =
    builtins ? currentSystem   # only defined in --impure evaluation
    && builtins.pathExists "/usr/local/bin/determinate-nixd";

  # Sway key names to AeroSpace's: "Shift+q" -> "shift-q", "Return" -> "enter"
  key = k: lib.toLower (builtins.replaceStrings [ "+" "Return" ] [ "-" "enter" ] k);

  # Each shared action as an AeroSpace command. null = AeroSpace has no
  # equivalent (no launcher, no parent containers, no scratchpad).
  # An action missing from here fails the build, so new ones get noticed.
  commands = {
    terminal = "exec-and-forget open -na ${pkgs.alacritty}/Applications/Alacritty.app";
    launcher = null;
    close = "close";
    reload = "reload-config";
    split-horizontal = "split horizontal";
    split-vertical = "split vertical";
    layout-stacking = "layout v_accordion";               # ≈ stacking
    layout-tabbed = "layout h_accordion";                 # ≈ tabbed
    layout-toggle-split = "layout tiles horizontal vertical";
    fullscreen = "fullscreen";
    focus-parent = null;
    toggle-floating = "layout floating tiling";
    scratchpad-show = null;
    scratchpad-move = null;
    mode-resize = "mode resize";
    # Same folder and filename format as the Sway setup
    screenshot-area = "exec-and-forget mkdir -p ~/Pictures/screenshots && screencapture -i ~/Pictures/screenshots/screenshot-$(date +%d-%m-%Y_%H-%M-%S).png";
  };

  # hjkl and the arrow keys both work, as in sway
  dirKeys = lib.concatLists (lib.mapAttrsToList (dir: k: [
    { inherit dir; key = k; }
    { inherit dir; key = dir; }
  ]) keys.directions);

  # $mod+1..9,0 for workspace 1..10
  wsKey = i: toString (lib.mod i 10);

  mainBindings =
    lib.mapAttrs' (k: action: lib.nameValuePair "${mod}-${key k}" commands.${action})
      (lib.filterAttrs (_: action: commands.${action} != null) keys.bindings)
    // lib.listToAttrs (map (d: lib.nameValuePair "${mod}-${d.key}" "focus ${d.dir}") dirKeys)
    // lib.listToAttrs (map (d: lib.nameValuePair "${mod}-shift-${d.key}" "move ${d.dir}") dirKeys)
    // lib.listToAttrs (lib.imap1 (i: ws: lib.nameValuePair "${mod}-${wsKey i}" "workspace ${ws}") keys.workspaces)
    // lib.listToAttrs (lib.imap1 (i: ws: lib.nameValuePair "${mod}-shift-${wsKey i}" "move-node-to-workspace ${ws}") keys.workspaces);

  resize = {
    left = "width -50";
    down = "height +50";
    up = "height -50";
    right = "width +50";
  };
  resizeBindings =
    lib.listToAttrs (map (d: lib.nameValuePair d.key "resize ${resize.${d.dir}}") dirKeys)
    // { enter = "mode main"; esc = "mode main"; };
in
{
  imports = [ ./menubar.nix ];   # the study timer's book in the menu bar (SwiftBar)

  nixpkgs.hostPlatform = "aarch64-darwin";

  # Determinate Nix (what install.sh installs) runs its own daemon, and
  # nix-darwin refuses to switch unless it keeps its hands off. An older
  # upstream install is still managed here. Detection needs --impure, which
  # rebuild always passes.
  nix.enable = !determinateNix;
  nix.settings = lib.mkIf (!determinateNix) {
    experimental-features = [ "nix-command" "flakes" ];
  };

  # The device name is set once by install.sh (scutil), not here

  system.primaryUser = user;
  users.users.${user}.home = "/Users/${user}";

  environment.systemPackages = with pkgs; [ git vim alacritty ];

  # GUI apps that aren't in nixpkgs, installed through Homebrew on rebuild.
  # cleanup = "none" (the default) leaves brew packages not listed here alone.
  homebrew = {
    enable = true;
    casks = [
      "vorssaint"   # menu bar toolkit; keep its window features off (AeroSpace handles windows)
    ];
  };

  # Font used by alacritty and nvim (vim.g.have_nerd_font = true)
  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  security.pam.services.sudo_local.touchIdAuth = true;

  system.defaults = {
    dock.autohide = true;
    dock.expose-group-apps = true;
    finder.AppleShowAllExtensions = true;
    NSGlobalDomain.AppleInterfaceStyle = "Dark";
    NSGlobalDomain._HIHideMenuBar = false;  # never auto-hide the menu bar
    spaces.spans-displays = false;          # "Displays have separate Spaces" on: menu bar on every display
    trackpad.Clicking = true;               # tap to click, like your Sway touchpad config
  };

  services.aerospace = {
    enable = true;
    settings = {
      # Needed for Sway-style splith/splitv
      enable-normalization-flatten-containers = false;
      enable-normalization-opposite-orientation-for-nested-containers = false;

      # No gaps
      gaps = {
        inner.horizontal = 0;
        inner.vertical = 0;
        outer.left = 0;
        outer.right = 0;
        outer.top = 0;
        outer.bottom = 0;
      };

      # 1–5 on the external monitor, 6–10 on the laptop screen.
      # If the external monitor is unplugged, 1–5 move to the laptop.
      workspace-to-monitor-force-assignment = {
        "1" = [ "secondary" "built-in" ];
        "2" = [ "secondary" "built-in" ];
        "3" = [ "secondary" "built-in" ];
        "4" = [ "secondary" "built-in" ];
        "5" = [ "secondary" "built-in" ];
        "6" = "built-in";
        "7" = "built-in";
        "8" = "built-in";
        "9" = "built-in";
        "10" = "built-in";
      };

      # Tile every new window, including the ones AeroSpace would normally
      # guess are dialogs (fixed-size windows like System Settings) and float.
      # ⌃⇧Space still toggles a single window back to floating.
      on-window-detected = [
        { run = [ "layout tiling" ]; }
      ];

      mode.main.binding = mainBindings;
      mode.resize.binding = resizeBindings;
    };
  };

  system.stateVersion = 6;
}
