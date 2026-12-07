# Mako from dnf. Sway starts it (`exec mako` in sway.nix), so no unit here.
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
    };
  };
}
