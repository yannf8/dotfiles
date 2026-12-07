# tmux: vim-flavoured, prefix Ctrl-a. Written to ~/.config/tmux/tmux.conf.
{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;

  # Same revisions tpm had installed. nixpkgs' resurrect is from 2022: it
  # defaults to ~/.tmux/resurrect and misses later restore fixes.
  resurrect = pkgs.tmuxPlugins.resurrect.overrideAttrs {
    version = "unstable-2023-03-06";
    src = pkgs.fetchFromGitHub {
      owner = "tmux-plugins";
      repo = "tmux-resurrect";
      rev = "cff343cf9e81983d3da0c8562b01616f12e8d548";
      hash = "sha256-2ZM23RQps2XO2OYX9NTZj5yIUZEv4ggYzjrJ9RxxLLg=";
      fetchSubmodules = true;   # tests symlink into lib/tmux-test
    };
  };
  continuum = pkgs.tmuxPlugins.continuum.overrideAttrs {
    version = "unstable-2024-01-20";
    src = pkgs.fetchFromGitHub {
      owner = "tmux-plugins";
      repo = "tmux-continuum";
      rev = "0698e8f4b17d6454c71bf5212895ec055c578da0";
      hash = "sha256-W71QyLwC/MXz3bcLR2aJeWcoXFI/A3itjpcWKAdVFJY=";
    };
  };
in
{
  programs.tmux = {
    enable = true;

    prefix = "C-a";                       # closer than Ctrl-b, which vim and readline keep; prefix Ctrl-a sends a real Ctrl-a
    mouse = true;                         # Shift+drag is still terminal selection
    historyLimit = 50000;                 # scrollback per pane
    baseIndex = 1;                        # windows and panes from 1, so prefix 1 is the leftmost key
    escapeTime = 10;                      # Esc reaches nvim instantly
    focusEvents = true;                   # nvim knows when its pane gains/loses focus
    terminal = "tmux-256color";
    keyMode = "vi";                       # copy mode, choose lists and the : prompt use vim keys
    customPaneNavigationAndResize = true; # prefix h/j/k/l moves, prefix H/J/K/L resizes (repeatable)
    resizeAmount = 5;
    clock24 = true;                       # tmux's own default; HM would write 12

    # HM would move the socket to $XDG_RUNTIME_DIR. Keep /tmp/tmux-$UID so
    # `tmux attach` still finds a server started before the switch.
    secureSocket = false;

    extraConfig = ''
      # Reload after editing:  prefix r
      # Every binding:         prefix ?     What one key does: prefix /
      # Full explanation:      ~/claude-projects/tmux/TMUX-GUIDE.md

      set  -g renumber-windows on     # close window 2 of 3 and window 3 becomes 2
      set  -g display-panes-time 2000 # prefix q shows pane numbers for 2 s
      set  -as terminal-features ",*:RGB"   # true colour for nvim themes

      # ============================================================
      #  Panes: no prefix at all, hold Alt and tap h/j/k/l. The fastest
      #  way to hop between the Claude pane and a reader pane.
      # ============================================================
      bind -n M-h select-pane -L
      bind -n M-j select-pane -D
      bind -n M-k select-pane -U
      bind -n M-l select-pane -R

      # ============================================================
      #  Splits: like :vsplit and :split, opening in the current directory
      # ============================================================
      bind v split-window -h -c "#{pane_current_path}"   # prefix v  side by side  (vim :vsplit)
      bind s split-window -v -c "#{pane_current_path}"   # prefix s  stacked       (vim :split)
      bind % split-window -h -c "#{pane_current_path}"   # the default keys still work,
      bind '"' split-window -v -c "#{pane_current_path}" # just in the current directory now

      # ============================================================
      #  Windows (tabs)
      # ============================================================
      bind c new-window -c "#{pane_current_path}"   # prefix c  new window here
      bind -r C-h previous-window                   # prefix Ctrl-h  previous window (repeatable)
      bind -r C-l next-window                       # prefix Ctrl-l  next window (repeatable)
      bind Tab last-window                          # prefix Tab  flip to last window (default l is now "pane right")

      # ============================================================
      #  Sessions
      # ============================================================
      bind S choose-tree -Zs          # prefix S  session tree (default s is now "split")

      # ============================================================
      #  Copy mode: scroll and yank with vim keys
      # ============================================================
      # ------------------------------------------------------------
      #  Three modes, shown bottom right:
      #    PROMPT  typing in Claude's prompt box (SHELL in a normal pane)
      #    SCROLL  Claude's transcript view: j/k, Ctrl-u/d, g/G through the whole chat
      #    COPY    tmux copy mode: vim cursor + /search over what's on screen
      #
      #  tmux can't see inside Claude, so it tracks SCROLL itself with a per-pane
      #  flag (@scroll): set when Ctrl-o opens the transcript, cleared when
      #  q / Esc / Ctrl-c / Ctrl-o closes it. The keys still reach Claude as normal.
      # ------------------------------------------------------------
      bind [ copy-mode                # prefix [    COPY mode in any pane

      # prefix Esc: SCROLL in a Claude pane, COPY anywhere else
      bind Escape if -F "#{==:#{pane_current_command},claude}" \
        { send-keys C-o ; if -F "#{@scroll}" { set -pu @scroll } { set -p @scroll 1 } ; refresh-client -S } \
        { copy-mode }

      # Ctrl-o pressed directly in Claude toggles SCROLL too
      bind -n C-o if -F "#{==:#{pane_current_command},claude}" \
        { send-keys C-o ; if -F "#{@scroll}" { set -pu @scroll } { set -p @scroll 1 } ; refresh-client -S } \
        { send-keys C-o }

      # Keys that close Claude's transcript: pass them through, then drop back to PROMPT.
      # When @scroll isn't set these just type the key as usual.
      bind -n q      if -F "#{@scroll}" { send-keys q      ; set -pu @scroll ; refresh-client -S } { send-keys q }
      bind -n Escape if -F "#{@scroll}" { send-keys Escape ; set -pu @scroll ; refresh-client -S } { send-keys Escape }
      bind -n C-c    if -F "#{@scroll}" { send-keys C-c    ; set -pu @scroll ; refresh-client -S } { send-keys C-c }
      bind P paste-buffer -p          # prefix P  paste (prefix ] still works)

      # Every yank also lands in the system clipboard
      ${lib.optionalString isLinux "set -s copy-command 'wl-copy'"}
      ${lib.optionalString isDarwin "set -s copy-command 'pbcopy'"}

      bind -T copy-mode-vi v      send -X begin-selection        # v  start selecting (like visual mode)
      bind -T copy-mode-vi C-v    send -X rectangle-toggle       # Ctrl-v  block selection
      bind -T copy-mode-vi y      send -X copy-pipe-and-cancel   # y  yank and leave copy mode
      bind -T copy-mode-vi i      send -X cancel                 # i  back to typing, like leaving normal mode
      # Esc: clear the selection if there is one, otherwise leave copy mode
      bind -T copy-mode-vi Escape if -F "#{selection_present}" { send -X clear-selection } { send -X cancel }

      # ============================================================
      #  Reading docs in vim on top of Claude
      #  prefix e: fuzzy-pick a .md under ~/claude-projects and open it read-only
      #  in nvim in a floating popup. :q closes the popup and you're back at the prompt.
      # ============================================================
      bind e display-popup -E -w 90% -h 90% -d "#{pane_current_path}" \
        'f=$(fd -t f -e md . ~/claude-projects | fzf --prompt="read> ") && nvim -R "$f"'

      # ============================================================
      #  Telescope-style finding (popups, rooted at the current pane's directory)
      #  prefix f: fuzzy-find a file by name (preview on the right), open it in nvim
      #  prefix g: live grep. Type to search file contents, Enter opens nvim at that line
      #  Esc cancels either one. prefix f replaces tmux's default "find window".
      # ============================================================
      bind f display-popup -E -w 90% -h 90% -d "#{pane_current_path}" \
        'f=$(fd -t f --hidden --exclude .git | fzf --prompt="find> " --preview "head -100 {}") && nvim "$f"'

      bind g display-popup -E -w 90% -h 90% -d "#{pane_current_path}" \
        'r=$(fzf --disabled --prompt="grep> " --delimiter=: \
              --bind "change:reload:rg --hidden --glob=!.git --line-number --no-heading --smart-case -- {q} || true" \
              --preview "rg --color=always -n -C5 -- {q} {1}") && nvim "+$(echo "$r" | cut -d: -f2)" "$(echo "$r" | cut -d: -f1)"'

      # ============================================================
      #  Vibe mode (just for fun)
      #  prefix V: name a session (blank = random silly name). It opens in ~/vibes/<name>,
      #  starts claude, and the PROMPT badge becomes a rainbow VIBE with rotating taglines.
      #  Script: ~/.config/tmux/vibe.sh (home/shared/tmux/vibe.sh)
      # ============================================================
      bind V command-prompt -p "🌈 vibe session name (blank = surprise me):" \
        { set -g @vibe_name "%%" ; run-shell "~/.config/tmux/vibe.sh new '#{client_name}'" }

      # ============================================================
      #  Reload
      # ============================================================
      bind r source-file ~/.config/tmux/tmux.conf \; display "tmux.conf reloaded"

      # ============================================================
      #  Status bar (gruvbox-ish, to match nvim)
      #  Bottom right: PREFIX (yellow) after Ctrl-a, then the mode of the active pane:
      #  COPY (purple), SCROLL (blue), PROMPT (green, Claude pane) or SHELL (grey).
      # ============================================================
      set  -g status-position bottom
      set  -g status-style "bg=#3c3836,fg=#ebdbb2"
      set  -g status-left  "#[bg=#458588,fg=#282828,bold] #S #[default] "
      set  -g status-left-length 30
      set  -g status-right-length 60
      set  -g status-right "#{?client_prefix,#[bg=#d79921 fg=#282828 bold] PREFIX #[default] ,}\
      #{?#{==:#{pane_mode},copy-mode},#[bg=#b16286 fg=#282828 bold] COPY ,\
      #{?#{@scroll},#[bg=#458588 fg=#282828 bold] SCROLL ,\
      #{?#{==:#{pane_current_command},claude},#{?#{@vibe},#(~/.config/tmux/vibe.sh badge),#[bg=#98971a fg=#282828 bold] PROMPT },#[bg=#665c54 fg=#ebdbb2 bold] SHELL }}}\
      #[default] %a %H:%M "
      setw -g window-status-format         " #I:#W#F "
      setw -g window-status-current-format "#[bg=#98971a,fg=#282828,bold] #I:#W#F "
      set  -g pane-border-style        "fg=#504945"
      set  -g pane-active-border-style "fg=#98971a"
      set  -g message-style            "bg=#d79921,fg=#282828"
      setw -g mode-style               "bg=#d79921,fg=#282828"

      # ============================================================
      #  Sessions survive a reboot (tmux-resurrect + tmux-continuum)
      #  continuum saves every 15 min and restores automatically the first
      #  time tmux starts after a reboot. Manual: prefix Ctrl-s save, prefix Ctrl-r restore.
      #  Saves stay outside this public repo.
      # ============================================================
      ${lib.optionalString isLinux ''
        # Where the saves already are on Fedora; the Mac keeps resurrect's default
        set -g @resurrect-dir '~/.local/share/tmux/resurrect'
      ''}
      set -g @resurrect-capture-pane-contents 'on'   # scrollback text comes back too
      set -g @resurrect-processes 'btop nvtop watch'  # on top of the defaults (vim/nvim/less/man/htop/top/tail...)
      set -g @continuum-restore 'on'                  # auto-restore when the tmux server starts
      set -g @continuum-save-interval '15'            # minutes

      # Loaded here, not through programs.tmux.plugins (which runs them before
      # this block): continuum hooks its save timer into status-right, so it
      # has to come after status-right is set.
      run-shell ${resurrect.rtp}
      run-shell ${continuum.rtp}
    '';
  };

  xdg.configFile."tmux/vibe.sh" = {
    source = ./tmux/vibe.sh;
    executable = true;
  };
}
