# MacBook Air (M1, 2020), "j313", on Fedora Asahi Remix: only what makes
# sense on this machine, on top of the aarch64 sway desktop. install.sh picks
# this target when /proc/device-tree/compatible says apple,j313.
#
# The top row as the Asahi kernel sends it (hid-apple, fnmode 3 = the
# printed function by default, Fn+key for F1-F12):
#   F1 F2    screen brightness          (sway.nix)
#   F3       Mission Control  KEY_SCALE  -> window picker (here)
#   F4       Spotlight        KEY_SEARCH -> launcher (here)
#   F5       Dictation        KEY_MICMUTE -> mic mute (sway.nix)
#   F6       Do Not Disturb   KEY_SLEEP  -> notifications off/on (here)
#   F7 F8 F9 previous, play/pause, next (sway.nix)
#   F10-F12  mute, volume down, up      (sway.nix)
# There are no keyboard-backlight keys, so Fn+F1 / Fn+F2 (the kernel sends
# plain F1 / F2 then) dim and brighten the keyboard. Apps no longer get F1
# and F2 as a result.
#
# install.sh swaps Fn and left Control in the kernel (hid_apple
# swap_fn_leftctrl), so the corner key is Control and Fn is the key
# printed "control".
{ pkgs, ... }:
let
  brightnessNotify = "${../home/linux/scripts/brightness-notify}";
  keyboardLight = step:
    "exec brightnessctl -d kbd_backlight set ${step} && ${brightnessNotify} kbd_backlight Keyboard";

  # F3: every window, as "workspace  app  title"; pick one to go to it
  windowPicker = pkgs.writeShellScript "window-picker" ''
    id=$(swaymsg -t get_tree | ${pkgs.jq}/bin/jq -r '
      .nodes[].nodes[] | select(.type == "workspace") | . as $ws
      | recurse(.nodes[]?, .floating_nodes[]?) | select(.pid != null)
      | "\(.id)\t\(if $ws.name == "__i3_scratch" then "scratchpad" else $ws.name end)  \(.app_id // .window_properties.class // "?")  \(.name // "")"
    ' | fuzzel --dmenu --with-nth=2 --accept-nth=1 --only-match --prompt-only="window: ") || exit 0
    [ -n "$id" ] && swaymsg "[con_id=$id] focus" >/dev/null
  '';

  # F6: mako's do-not-disturb mode (mako.nix hides everything in it)
  doNotDisturb = pkgs.writeShellScript "do-not-disturb" ''
    if makoctl mode | grep -qx do-not-disturb; then
      makoctl mode -r do-not-disturb >/dev/null
      notify-send -r 9994 "Do not disturb" "Off"
    else
      makoctl mode -a do-not-disturb >/dev/null
      notify-send -a dnd -r 9994 -t 2000 "Do not disturb" "On"
    fi
  '';
in
{
  wayland.windowManager.sway.config = {
    keybindings = {
      "--locked F1" = keyboardLight "10%-";
      "--locked F2" = keyboardLight "+10%";
      "XF86LaunchA" = "exec ${windowPicker}";
      "XF86Search" = "exec $menu";
      "XF86Sleep" = "exec ${doNotDisturb}";
    };

    # The F6 key is KEY_SLEEP, which logind takes as "suspend now"
    # (HandleSuspendKey=suspend). KDE blocks that itself; under sway this
    # does, for as long as sway runs, so F6 only toggles Do Not Disturb.
    startup = [{
      command = "systemd-inhibit --what=handle-suspend-key --who=sway --why='F6 is Do Not Disturb' --mode=block sleep infinity";
    }];
  };

  # Without a pin waybar adds up every battery-type power supply
  programs.waybar.settings.main.battery.bat = "macsmc-battery";
}
