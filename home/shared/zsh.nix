# zsh is the login shell on both machines. It comes from dnf on Fedora and
# ships with macOS, so home-manager only writes the startup files.
{ config, lib, ... }:
{
  programs.zsh = {
    enable = true;
    package = null;                         # the system zsh, not a second copy from Nix
    dotDir = config.home.homeDirectory;     # keep ~/.zshrc (HM moves it to ~/.config/zsh from 26.05)

    # home-manager would turn on compinit and a 10000-line shared history file.
    # The stow config had neither, so this keeps zsh's own defaults and startup time.
    enableCompletion = false;
    history = {
      size = 30;
      save = 0;               # SAVEHIST=0: nothing is written to the history file
      append = true;
      ignoreDups = false;
      ignoreSpace = false;
      share = false;
    };

    # zsh picks vi keys if EDITOR contains "vi". Pin emacs keys (as now) so
    # setting EDITOR=nvim somewhere doesn't change line editing.
    defaultKeymap = "emacs";

    # No Rust on the Mac yet, hence the check
    envExtra = ''
      [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
    '';

    initContent = lib.mkMerge [
      ''
        PROMPT='%F{cyan}%n@%m%f:%F{magenta}%~%f%# '

        # Fuzzy-pick a file, edit it, then cd to its directory
        vf() {
            local file
            file=$(fzf) || return

            nvim "$file"
            cd -- "$(dirname -- "$file")"
        }

        # Here rather than home.sessionPath so ~/.local/bin stays first in every
        # shell (it holds a swaylock wrapper that must win over /usr/bin)
        export PATH="$HOME/.local/bin:$PATH"

        # `help` is a bash builtin; zsh's equivalent is run-help, which ships aliased
        # to `man`. Unalias it so it uses the per-builtin help files in $HELPDIR.
        unalias run-help 2>/dev/null
        autoload -Uz run-help
        autoload -Uz run-help-git run-help-ip run-help-openssl run-help-sudo
        alias help=run-help
      ''

      # Machine-local settings (toolchain paths, licence servers), not tracked.
      # Last, so they win over anything a machine's own module adds.
      (lib.mkAfter ''
        [ -f ~/.zshrc.local ] && source ~/.zshrc.local
      '')
    ];
  };
}
