# Mako from dnf. Sway starts it (`exec mako` in sway.nix), so no unit here.
{ lib, ... }:
{
  services.mako = {
    enable = true;
    package = null;
    settings = {
      anchor = "center";
      max-visible = 1;
      default-timeout = 3000;

      background-color = "#1e1e2e";
      text-color = "#cdd6f4";
      border-color = "#89b4fa";
      border-size = 2;

      padding = 15;
      margin = 20;
      width = 300;
      height = 100;

      # Grok Bot notifications stay up in the corner until dismissed
      "app-name=\"Grok Bot\"" = {
        anchor = "top-right";
        default-timeout = 0;
        ignore-timeout = 1;
      };

      # Do not disturb (`makoctl mode -t do-not-disturb`): notifications
      # are kept, not shown; they come back with `makoctl restore`. The
      # toggle's own "on" bubble (app-name dnd) still shows.
      "mode=do-not-disturb" = {
        invisible = 1;
      };
      "mode=do-not-disturb app-name=dnd" = {
        invisible = 0;
      };
    };
  };

  # home-manager's reload hook calls a bare `makoctl`, but activation runs
  # with Nix's PATH, which doesn't have dnf's /usr/bin
  xdg.configFile."mako/config".onChange = lib.mkForce ''
    /usr/bin/makoctl reload || true
  '';
}
