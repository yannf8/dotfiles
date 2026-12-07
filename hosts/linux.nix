# Any Linux that isn't NixOS (Fedora here). GUI apps that need the distro's
# GPU drivers or PAM (sway, swaylock, waybar, alacritty) come from its
# package manager; home-manager only writes their config.
{ user, ... }:
{
  home.username = user;
  home.homeDirectory = "/home/${user}";
  home.stateVersion = "25.11";

  # Not NixOS: set XDG_DATA_DIRS etc. so Nix-installed apps are found
  targets.genericLinux.enable = true;

  # GUI apps come from the distro, so no Nix package needs the GPU drivers
  # (and every rebuild stops nagging to set them up)
  targets.genericLinux.gpu.enable = false;
}
