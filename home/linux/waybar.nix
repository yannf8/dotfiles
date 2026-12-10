# Waybar from dnf, run by Fedora's packaged waybar.service; this writes its
# config, style and a restart drop-in.
{ config, lib, pkgs, ... }:
let
  # A terminal tool in a centred floating window (sway.nix floats the
  # floating-tui app_id). waybar runs as a systemd unit whose PATH has only
  # /usr/bin, so Nix tools are called by their store path.
  popup = cmd: "alacritty --class floating-tui -e ${cmd}";
  htop = sortKey: popup "${pkgs.htop}/bin/htop --sort-key ${sortKey}";
in
{
  programs.waybar = {
    enable = true;
    # Not nullable in HM: an empty stand-in, the binary is /usr/bin/waybar
    package = pkgs.emptyDirectory;
    # systemd.enable stays off: HM's own unit would clash with the packaged
    # one. Without it, a switch sends waybar SIGUSR2 so it reloads.

    style = ./waybar/style.css;

    settings.main = {
      # Host-local battery name ("bat": BAT0 on the X1) in the gitignored
      # config.local; the M1 Air's is in hosts/macbook-air-m1.nix. Values
      # here win over it.
      # Without a pin waybar adds up every type=Battery supply, so a
      # plugged-in DualSense drags the percentage off.
      include = [ "~/.config/waybar/config.local" ];
      layer = "top";
      position = "top";
      height = 30;
      spacing = 4;
      modules-left = [ "sway/workspaces" "sway/mode" "sway/scratchpad" ];
      modules-center = [ "clock#1" "clock#2" "clock#3" ];
      modules-right = [ "pulseaudio" "bluetooth" "network" "cpu" "memory" "battery" ];

      "sway/mode" = {
        format = "<span style=\"italic\">{}</span>";
      };
      "sway/scratchpad" = {
        format = "{icon} {count}";
        show-empty = false;
        format-icons = [ "" "" ];
        tooltip = true;
        tooltip-format = "{app}: {title}";
      };
      "clock#1" = {
        tooltip = false;
        format = "{:%Y-%m-%d}";
      };
      "clock#2" = {
        tooltip = false;
        format = "{:%a}";
      };
      "clock#3" = {
        tooltip = false;
        format = "{:%H:%M}";
      };
      pulseaudio = {
        format = "{volume}% {icon} {format_source}";
        format-bluetooth = "{volume}% {icon}  {format_source}";
        format-bluetooth-muted = "󰖁 {icon}   {format_source}";
        format-muted = "󰖁 {format_source}";
        format-source = "{volume}% ";
        format-source-muted = "";
        format-icons = {
          headphone = "";
          hands-free = "";
          headset = "";
          phone = "";
          portable = "";
          car = "";
          default = [ "" "" "" ];
        };
        # Click: the mixer (outputs, inputs, per-app volume). Right-click:
        # mute. Scroll: volume.
        on-click = "pavucontrol";
        on-click-right = "pactl set-sink-mute @DEFAULT_SINK@ toggle";
        scroll-step = 5;
      };
      network = {
        interval = 30;
        format-wifi = " {essid}";
        format-ethernet = "󰈀 {ifname}";
        format-disconnected = "Disconnected ⚠";
        tooltip-format = "{ifname}\nIP: {ipaddr}\nGateway: {gwaddr}";
        tooltip-format-wifi = "{essid} ({signalStrength}%)\nIP: {ipaddr}\nGateway: {gwaddr}";
        # Click: join a Wi-Fi network (nmtui, from dnf's NetworkManager-tui).
        # Right-click: edit every connection, VPNs and hotspot included.
        on-click = popup "nmtui connect";
        on-click-right = popup "nmtui edit";
      };
      # Click: pair and connect devices (blueman, from dnf). Right-click:
      # Bluetooth on/off.
      bluetooth = {
        format = "󰂯";
        format-off = "󰂲";
        format-disabled = "󰂲";
        format-connected = "󰂱 {device_alias}";
        format-connected-battery = "󰂱 {device_alias} {device_battery_percentage}%";
        tooltip-format = "{controller_alias}: {status}";
        tooltip-format-connected = "{controller_alias}: {num_connections} connected\n{device_enumerate}";
        tooltip-format-enumerate-connected = "{device_alias}";
        on-click = "blueman-manager";
        on-click-right = "if bluetoothctl show | grep -q 'Powered: yes'; then bluetoothctl power off; else bluetoothctl power on; fi";
      };
      cpu = {
        interval = 10;
        format = "{usage}% ";
        tooltip = false;
        # Click: htop, busiest processes first
        on-click = htop "PERCENT_CPU";
      };
      memory = {
        interval = 10;
        # Click: htop, biggest processes first
        on-click = htop "PERCENT_MEM";
        format = "{}% ";
      };
      battery = {
        interval = 30;
        states = {
          warning = 30;
          critical = 15;
        };
        format = "{capacity}% {icon}";
        format-full = "{capacity}% {icon}";
        format-charging = "{capacity}% {icon}";
        format-plugged = "{capacity}% ";
        format-alt = "{time} {icon}";
        # Click flips between percentage and time left (format-alt);
        # hovering shows both and the power draw
        tooltip-format = "{capacity}%, {timeTo}\n{power:.1f} W";
        format-icons = [ "" "" "" "" "" ];
      };

      # Not in modules-right yet: where apps put their status icons
      tray = {
        spacing = 10;
      };
    };
  };

  # Start the packaged waybar.service with sway, and only with sway: its
  # own WantedBy=graphical-session.target would also put it on KDE.
  # sway-session.target comes up once Fedora's sway-systemd has imported
  # WAYLAND_DISPLAY, so waybar finds the compositor. Same as
  # `systemctl --user add-wants sway-session.target waybar.service`.
  xdg.configFile."systemd/user/sway-session.target.wants/waybar.service".source =
    config.lib.file.mkOutOfStoreSymlink "/usr/lib/systemd/user/waybar.service";

  # Drop-in over the packaged waybar.service. The battery module aborts the
  # whole bar (SIGABRT) if a power_supply device vanishes mid-scan, as a
  # DualSense re-enumerating over USB does; config can't prevent it (upstream
  # refreshBatteries() iterates before the "bat" filter). So restart it, and
  # never give up after a burst of crashes from a flaky cable.
  # HM links the file into a real waybar.service.d/ directory; systemd
  # ignores a drop-in directory that is itself a symlink.
  xdg.configFile."systemd/user/waybar.service.d/override.conf".text =
    lib.generators.toINI { } {
      Unit.StartLimitIntervalSec = 0;
      Service = {
        Restart = "always";
        RestartSec = 1;
      };
    };
}
