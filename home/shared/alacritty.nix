# Alacritty: dnf installs it on Fedora (a Nix build can't use Fedora's GPU
# drivers), Nix on the Mac.
{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
  font = style: { family = "JetBrainsMono Nerd Font Mono"; inherit style; };
in
{
  programs.alacritty = {
    enable = true;
    package = lib.mkIf isLinux null;

    settings = lib.mkMerge [
      {
        font = {
          size = 13.0;
          normal = font "Regular";
          bold = font "Bold";
          italic = font "Italic";
          bold_italic = font "Bold Italic";
        };

        # Shift+Enter sends Esc+Enter, so Claude Code takes it as a newline
        # instead of submitting
        keyboard.bindings = [
          { key = "Return"; mods = "Shift"; chars = builtins.fromJSON ''"\u001b\r"''; }
        ];
      }

      (lib.mkIf isDarwin {
        # Keeps text away from macOS's rounded window corners
        window.padding = { x = 10; y = 10; };

        # Option acts as Alt, like on Linux (tmux Alt bindings, nvim <M-...> maps)
        window.option_as_alt = "Both";
      })
    ];
  };

  # The font above. darwin.nix installs it system-wide on the Mac; here it
  # comes from Nix and fontconfig is told where to find it.
  fonts.fontconfig.enable = lib.mkIf isLinux true;
  home.packages = lib.mkIf isLinux [ pkgs.nerd-fonts.jetbrains-mono ];
}
