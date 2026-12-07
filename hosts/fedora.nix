# Fedora laptop. Sway, waybar, mako, fuzzel and alacritty come from dnf
# (Nix-built GUI apps can't use Fedora's GPU drivers or PAM); home-manager
# only writes their config here.
{
  home.username = "yannf";
  home.homeDirectory = "/home/yannf";
  home.stateVersion = "25.11";

  # Not NixOS: set XDG_DATA_DIRS etc. so Nix-installed apps are found
  targets.genericLinux.enable = true;
}
