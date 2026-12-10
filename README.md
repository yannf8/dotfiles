# dotfiles

My Linux and macOS setup as one [home-manager](https://github.com/nix-community/home-manager) flake: it's keyboard-driven, with vim keys everywhere and the same window-manager keys on sway and AeroSpace.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/yannf8/dotfiles/main/install.sh | bash
```

The installer works out whether it's on macOS or Linux and:
- updates the system and installs Nix (and Homebrew on a Mac)
- installs what nvim needs (compilers, clangd, TeX), Tailscale, Claude Code and desktop apps
- signs you in to GitHub
- asks for your name, email and device name
- removes old symlinked dotfiles
- applies the config

Pressing Enter takes the default for every question. `--yes` skips all of them, and `--dry-run` shows what would happen.

## Use

Edit the config, then run `rebuild`. Flakes only see files that git tracks, so `git add` new files first.

## Layout

| Path | What |
|---|---|
| `home/shared` | zsh, tmux, nvim, git, alacritty, CLI tools (`cli.nix`): every machine |
| `home/linux` | sway, waybar, mako, fuzzel |
| `home/darwin` | Mac-only home bits |
| `home/keys.nix` | Window-manager keys for sway and AeroSpace |
| `hosts/linux.nix` | Standalone home-manager on any Linux |
| `hosts/macbook-air-m1.nix` | MacBook Air (M1, 2020) on Asahi: top-row keys, keyboard backlight; the installer picks it on that machine |
| `hosts/mac` | nix-darwin: AeroSpace, macOS defaults, Homebrew casks |

On Linux, GUI apps (sway, waybar, alacritty) come from the distro, and Nix only writes their config.

Machine-local settings stay untracked:
- `~/.config/git/config.local`: name and email
- `~/.config/dotfiles/target`: which config `rebuild` applies
- `~/.zshrc.local`
- `~/.config/sway/config.d/`
- `~/.config/waybar/config.local`
