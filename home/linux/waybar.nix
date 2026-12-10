# Waybar from dnf, run by Fedora's packaged waybar.service; this writes its
# config, style and a restart drop-in.
{ config, lib, pkgs, ... }:
{
  programs.waybar = {
    enable = true;
    # Not nullable in HM: an empty stand-in, the binary is /usr/bin/waybar
    package = pkgs.emptyDirectory;
    # systemd.enable stays off: HM's own unit would clash with the packaged
    # one. Without it, a switch sends waybar SIGUSR2 so it reloads.

    style = ./waybar/style.css;

    settings.main = {
      # Host-local battery name ("bat": BAT0 on the X1, macsmc-battery on the
      # M1 Air) in the gitignored config.local. Values here win over it.
      # Without a pin waybar adds up every type=Battery supply, so a
      # plugged-in DualSense drags the percentage off.
      include = [ "~/.config/waybar/config.local" ];
      layer = "top";
      position = "top";
      height = 30;
      spacing = 4;
      modules-left = [ "sway/workspaces" "sway/mode" "sway/scratchpad" ];
      modules-center = [ "clock#1" "clock#2" "clock#3" ];
      modules-right = [ "pulseaudio" "network" "cpu" "memory" "battery" ];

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
        on-click = "pavucontrol";
      };
      network = {
        interval = 30;
        format-wifi = " {essid}";
        format-disconnected = "Disconnected ⚠";
        tooltip-format = "{ifname}\nIP: {ipaddr}\nGateway: {gwaddr}";
      };
      cpu = {
        interval = 10;
        format = "{usage}% ";
        tooltip = false;
      };
      memory = {
        interval = 10;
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
        format-icons = [ "" "" "" "" "" ];
      };

      # Defined but not in any modules-* list, so unused
      keyboard-state = {
        numlock = true;
        capslock = true;
        format = "{name} {icon}";
        format-icons = {
          locked = "";
          unlocked = "";
        };
      };
      tray = {
        spacing = 10;
      };
      temperature = {
        critical-threshold = 80;
        format = "{temperatureC}°C {icon}";
        format-icons = [ "" "" "" ];
      };
      backlight = {
        interval = 30;
        format = "{percent}% {icon}";
        format-icons = [ "🌑" "🌘" "🌗" "🌖" "🌕" ];
      };
      "battery#bat2" = {
        bat = "BAT2";
      };
      power-profiles-daemon = {
        format = "{icon}";
        tooltip-format = "Power profile: {profile}\nDriver: {driver}";
        tooltip = true;
        format-icons = {
          default = "";
          performance = "";
          balanced = "";
          power-saver = "";
        };
      };
      "custom/media" = {
        format = "{icon} {text}";
        return-type = "json";
        max-length = 40;
        format-icons = {
          spotify = "";
          default = "🎜";
        };
        escape = true;
        exec = "$HOME/.config/waybar/mediaplayer.py 2> /dev/null";
      };
      "custom/power" = {
        format = "⏻ ";
        tooltip = false;
        menu = "on-click";
        menu-file = "$HOME/.config/waybar/power_menu.xml";
        menu-actions = {
          shutdown = "shutdown";
          reboot = "reboot";
          suspend = "systemctl suspend";
          hibernate = "systemctl hibernate";
        };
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
