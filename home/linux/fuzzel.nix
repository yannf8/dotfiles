# Fuzzel from dnf, the launcher on $mod+space
{
  programs.fuzzel = {
    enable = true;
    package = null;
    settings = {
      main = {
        font = "JetBrains Mono:size=14";
        dpi-aware = "yes";
        width = 40;
        lines = 10;
        horizontal-pad = 20;
        vertical-pad = 14;
        inner-pad = 10;
        icon-theme = "Adwaita";
        terminal = "alacritty";
        prompt = ''""''; # no prompt
      };
      colors = {
        background = "1e1e2eff";
        text = "dcd7baff";
        match = "89b4faff";
        selection = "313244ff";
        selection-text = "ffffffff";
        selection-match = "89b4faff";
        border = "89b4faff";
      };
      border = {
        width = 2;
        radius = 10;
      };
    };
  };
}
