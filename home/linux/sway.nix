# Sway from dnf; this only writes ~/.config/sway/config. The $mod bindings
# come from home/keys.nix so the Mac (AeroSpace) gets the same keys.
{ lib, ... }:
let
  keys = import ../keys.nix;
  inherit (keys) directions;

  screenshot = target:
    # grim can't create the folder itself, so make sure it's there
    ''exec mkdir -p "$HOME/Pictures/screenshots" && grimshot --notify save ${target} "$HOME/Pictures/screenshots/screenshot-$(date +'%d-%m-%Y_%H-%M-%S').png"'';

  # Action names from keys.nix -> sway commands
  actions = {
    terminal = "exec $term";
    launcher = "exec $menu";
    close = "kill";
    reload = "reload";
    split-horizontal = "splith";
    split-vertical = "splitv";
    layout-stacking = "layout stacking";
    layout-tabbed = "layout tabbed";
    layout-toggle-split = "layout toggle split";
    fullscreen = "fullscreen";
    focus-parent = "focus parent";
    toggle-floating = "floating toggle";
    scratchpad-show = "scratchpad show";
    scratchpad-move = "move scratchpad";
    mode-resize = ''mode "resize"'';
    screenshot-area = screenshot "area";
  };
  command = a: actions.${a} or (throw "sway.nix: no sway command for keys.nix action '${a}'");

  # hjkl plus the arrow keys
  arrows = { left = "Left"; down = "Down"; up = "Up"; right = "Right"; };
  dirKeys = dir: [ directions.${dir} arrows.${dir} ];
  forDirs = f: lib.mergeAttrsList (lib.concatMap
    (dir: map (key: f dir key) (dirKeys dir))
    (lib.attrNames directions));

  # $mod+1..9,0 -> workspace 1..10
  workspaceKeys = lib.mergeAttrsList (lib.imap1 (i: ws:
    let key = toString (lib.mod i 10); in {
      "$mod+${key}" = "workspace number ${ws}";
      "$mod+Shift+${key}" = "move container to workspace number ${ws}";
    }) keys.workspaces);

  tableKeys = lib.mapAttrs' (k: a: lib.nameValuePair "$mod+${k}" (command a)) keys.bindings;

  # Not in the shared table: sway-only keys
  volumeNotify = "${./scripts/volume-notify}";
  brightnessNotify = "${./scripts/brightness-notify}";
  font = { names = [ "JetBrainsMono Nerd Font" ]; size = 13.0; };

  # swaylock from dnf; -f returns once it's locked. Used by $mod+Escape and
  # by swayidle, so the idle lock and the key lock look the same.
  lock = "swaylock -f -c 1e1e2e";

  # Idle: sleep after 20 minutes without input, the same as a short press of
  # the power key (logind, set up by install.sh). Always lock before sleep
  # (idle, lid closed, power key, sleep key), so the laptop never wakes
  # unlocked. swayidle from dnf; -w waits for the lock before the system
  # sleeps. Fullscreen windows and apps that ask (a video) hold it off.
  idle = lib.concatStringsSep " " [
    "swayidle -w"
    "timeout 1200 'systemctl suspend'"
    "before-sleep '${lock}'"
  ];

  linuxKeys = {
    "$mod+Shift+e" = "exec swaynag -t warning -m 'You pressed the exit shortcut. Do you really want to exit sway? This will end your Wayland session.' -B 'Yes, exit sway' 'swaymsg exit'";

    # --locked: media keys work on the lock screen too
    "--locked XF86AudioMute" = ''exec pactl set-sink-mute \@DEFAULT_SINK@ toggle && ${volumeNotify}'';
    "--locked XF86AudioLowerVolume" = ''exec pactl set-sink-volume \@DEFAULT_SINK@ -5% && ${volumeNotify}'';
    "--locked XF86AudioRaiseVolume" = ''exec pactl set-sink-volume \@DEFAULT_SINK@ +5% && ${volumeNotify}'';
    "--locked XF86AudioMicMute" = ''exec pactl set-source-mute \@DEFAULT_SOURCE@ toggle && notify-send -r 9993 "Microphone" "$(pactl get-source-mute @DEFAULT_SOURCE@ | awk '{print $2}')"'';
    "--locked XF86MonBrightnessDown" = "exec brightnessctl set 5%- && ${brightnessNotify}";
    "--locked XF86MonBrightnessUp" = "exec brightnessctl set +5% && ${brightnessNotify}";

    # Media keys: whatever is playing (Spotify, Firefox, mpv), via MPRIS
    "--locked XF86AudioPlay" = "exec playerctl play-pause";
    "--locked XF86AudioPause" = "exec playerctl pause";
    "--locked XF86AudioPrev" = "exec playerctl previous";
    "--locked XF86AudioNext" = "exec playerctl next";

    # Lock the screen. ~/.config/sway/config.d can rebind this to a
    # machine's own locker.
    "$mod+Escape" = "exec ${lock}";

    # Full screen and area to ~/Pictures/screenshots/
    "Print" = screenshot "screen";
    "Shift+Print" = screenshot "area";
  };
in
{
  wayland.windowManager.sway = {
    enable = true;
    package = null;

    # Fedora's sway-systemd already starts sway-session.target from
    # /etc/sway/config.d; HM's would shadow the packaged target.
    systemd.enable = false;

    # HM default. It also installs a Nix Xwayland that sway never runs
    # (wlroots starts /usr/bin/Xwayland), but false writes `xwayland disable`
    # and X apps stop working.
    xwayland = true;

    # Kept as variables: the config.d drop-ins (swaylock chooser) use $mod
    extraConfigEarly = ''
      set $mod Mod4
      set $left ${directions.left}
      set $down ${directions.down}
      set $up ${directions.up}
      set $right ${directions.right}
      set $term alacritty
      set $menu fuzzel
    '';

    config = {
      modifier = "$mod";
      terminal = "$term";
      menu = "$menu";
      left = "$left";
      down = "$down";
      up = "$up";
      right = "$right";

      fonts = font;

      # HM defaults that differ from sway's own; set back to sway's
      focus.wrapping = "yes";
      focus.newWindow = "urgent";

      keybindings =
        forDirs (dir: key: { "$mod+${key}" = "focus ${dir}"; })
        // forDirs (dir: key: { "$mod+Shift+${key}" = "move ${dir}"; })
        // workspaceKeys
        // tableKeys
        // linuxKeys;

      modes.resize =
        let
          resize = {
            left = "resize shrink width 10px";
            down = "resize grow height 10px";
            up = "resize shrink height 10px";
            right = "resize grow width 10px";
          };
        in
        forDirs (dir: key: { ${key} = resize.${dir}; })
        // {
          Return = ''mode "default"'';
          Escape = ''mode "default"'';
        };

      input."type:touchpad" = {
        dwt = "enabled";
        tap = "enabled";
        natural_scroll = "enabled";
        middle_emulation = "enabled";
        scroll_factor = "0.5";
      };

      # waybar runs as a systemd user unit (waybar.nix), not from here, so a
      # crash doesn't leave the session bar-less. This swaybar stays hidden.
      bars = [{
        command = "swaybar"; # dnf's, not a Nix-built one
        fonts = font; # what swaybar would inherit anyway
        mode = "invisible";
        statusCommand = "while date +'%Y-%m-%d %X'; do sleep 1; done";
        colors = {
          statusline = "#ffffff";
          background = "#323232";
          inactiveWorkspace = { border = "#32323200"; background = "#32323200"; text = "#5c5c5c"; };
        };
      }];

      startup = [
        { command = "mako"; }
        { command = idle; }
        # Bluetooth pairing agent and auto-connect (blueman from dnf). Its
        # autostart entry is for desktops that run them; sway doesn't.
        { command = "blueman-applet"; }
      ];

      window.commands = [
        # No idle lock while something is fullscreen (a video, a call)
        { criteria.app_id = ".*"; command = "inhibit_idle fullscreen"; }
        { criteria.class = ".*"; command = "inhibit_idle fullscreen"; }
        # Terminal tools opened from waybar (nmtui, htop): a centred pop-up
        # rather than a new tile
        {
          criteria.app_id = "floating-tui";
          command = "floating enable, resize set width 960 px height 640 px, move position center";
        }
      ];
    };

    # Must stay last: config.d holds host-local overrides (gitignored), like
    # the monitor layout or a different locker on $mod+Escape
    extraConfig = ''
      include /etc/sway/config.d/*
      include ~/.config/sway/config.d/*
    '';
  };
}
