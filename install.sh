#!/usr/bin/env bash
# install.sh: set up these dotfiles on macOS or Linux.
#
#   ./install.sh                  from a clone
#   curl -fsSL https://raw.githubusercontent.com/yannf8/dotfiles/main/install.sh | bash
#
#   --yes       take every default without asking
#   --dry-run   print what would be done and change nothing
#
# Safe to run again: each step checks what's already there and skips it.
# Written for bash 3.2 too, since that is /bin/bash on macOS.
set -euo pipefail

REPO_URL=${DOTFILES_REPO:-https://github.com/yannf8/dotfiles.git}
DEFAULT_DIR=$HOME/dotfiles
BACKUP_EXT=before-home-manager
NIX_FLAGS=(--extra-experimental-features "nix-command flakes")

# What home/linux/*.nix runs, as "command:fedora-package"
DESKTOP_NEEDS=(
  sway:sway swaylock:swaylock swayidle:swayidle waybar:waybar mako:mako
  fuzzel:fuzzel alacritty:alacritty grimshot:grimshot
  brightnessctl:brightnessctl pactl:pulseaudio-utils wpctl:wireplumber
  notify-send:libnotify pavucontrol:pavucontrol playerctl:playerctl
  nmtui:NetworkManager-tui blueman-manager:blueman wl-copy:wl-clipboard
  firefox:firefox
)
DESKTOP_FONT_PKG=jetbrains-mono-fonts-all   # fuzzel's "JetBrains Mono"

# What nvim's config needs from the system rather than Nix (big, or tied
# to the OS; home/shared/nvim.nix says which plugin uses what)
FEDORA_DEV_PKGS=(
  gcc gcc-c++ make gdb clang-tools-extra       # C/C++ builds, clangd
  git curl unzip openssh-clients wl-clipboard  # git, live-share, clipboard
  zathura zathura-pdf-mupdf                    # PDF viewer for vimtex and markdown-pdf
  latexmk texlive-scheme-basic texlive-xetex texlive-latexindent
  texlive-collection-latexrecommended texlive-collection-fontsrecommended
  # LaTeX packages pandoc's PDF template loads
  texlive-framed texlive-upquote texlive-ulem texlive-soul texlive-multirow
  texlive-wrapfig texlive-titling texlive-needspace texlive-adjustbox
  texlive-csquotes texlive-threeparttable texlive-selnolig
  liberation-sans-fonts adwaita-mono-fonts     # markdown-pdf's default fonts
)
# The same LaTeX packages for BasicTeX's tlmgr (which doesn't pull in
# adjustbox's collectbox by itself)
MAC_TEX_PKGS=(
  latexmk framed upquote ulem soul multirow wrapfig titling needspace
  adjustbox collectbox csquotes threeparttable selnolig
)
MAC_TLMGR=/Library/TeX/texbin/tlmgr
YUM_REPOS=/etc/yum.repos.d

# Desktop apps, one per line:
#   name | Fedora: dnf:package[:repo] or flatpak:id | command that means it's
#   already there (any install method) | macOS cask | macOS app
# Fedora prefers the distro or the vendor's own rpm repo, else Flathub.
APPS=(
  "Spotify|flatpak:com.spotify.Client|spotify|spotify|Spotify.app"
  "Thunderbird|dnf:thunderbird|thunderbird|thunderbird|Thunderbird.app"
  "Zoom|flatpak:us.zoom.Zoom|zoom|zoom|zoom.us.app"
  "KiCad|dnf:kicad|kicad|kicad|KiCad"
  "Parsec|flatpak:com.parsecgaming.parsec|parsecd|parsec|Parsec.app"
  "Cloudflare WARP|dnf:cloudflare-warp:warp|warp-cli|cloudflare-warp|Cloudflare WARP.app"
)
# Old locations the config replaces with a new path. git and tmux would
# still read these on top of the new files.
SUPERSEDED=(.gitconfig .tmux.conf)

# Checked for old symlinks when the config can't be evaluated
FALLBACK_PATHS=(
  .zshrc .zshenv .zprofile .bashrc .bash_profile .profile .gitconfig
  .tmux.conf .clangd .config/nvim .config/tmux .config/git .config/gh
  .config/alacritty .config/fastfetch .config/sway .config/waybar
  .config/mako .config/fuzzel
)

YES=0
DRY_RUN=0
OS=""            # mac | linux
DISTRO=""
ARCH=""
DOTFILES=""
REPO_READY=0
TARGET=""
GIT_NAME=""
GIT_EMAIL=""
SUDO_KEEPALIVE_PID=""
INSTALLED=()     # for the summary
NEXT_STEPS=()
USER=${USER:-$(id -un)}
export USER

# ---------------------------------------------------------------- output

say()  { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

# ~/x instead of /home/me/x in messages
# (via a variable: how a literal \~ in the replacement comes out varies by bash version)
pretty() { local tilde='~'; printf '%s' "${1/#$HOME/$tilde}"; }

# run CMD...: run it, or under --dry-run only print it
run() {
  if (( DRY_RUN )); then
    local shown=("$@")
    case ${shown[0]} in
      *_cmd) shown[0]=${shown[0]%_cmd} ;;   # git_cmd -> git, brew_cmd -> brew
    esac
    printf '  would run:'
    printf ' %q' "${shown[@]}"
    printf '\n'
  else
    "$@"
  fi
}

# For the summary at the end
installed() { INSTALLED+=("$*"); }
next_step() { NEXT_STEPS+=("$*"); }

# join A B C -> "A, B, C"
join() {
  local out=$1
  shift
  while (( $# )); do out="$out, $1"; shift; done
  printf '%s' "$out"
}

# ---------------------------------------------------------------- questions
# Answers come from /dev/tty, so they work under `curl ... | bash` too.

# ask VAR "Question" DEFAULT: Enter keeps the default
ask() {
  local var=$1 prompt=$2 default=$3 answer=""
  if (( YES )); then
    say "$prompt [$default] $default"
    answer=$default
  else
    read -r -p "$prompt [$default] " answer </dev/tty || answer=""
    answer=${answer:-$default}
  fi
  printf -v "$var" '%s' "$answer"
}

# confirm "Question" y|n: true for yes
confirm() {
  local prompt=$1 default=$2 hint answer=""
  if [[ $default == y ]]; then hint=Y/n; else hint=y/N; fi
  if (( YES )); then
    say "$prompt [$hint] $default"
    answer=$default
  else
    read -r -p "$prompt [$hint] " answer </dev/tty || answer=""
    answer=${answer:-$default}
  fi
  case $answer in
    [Yy]*) return 0 ;;
    *) return 1 ;;
  esac
}

# ---------------------------------------------------------------- helpers

have() { command -v "$1" >/dev/null 2>&1; }

nix_cmd() { nix "${NIX_FLAGS[@]}" "$@"; }

# git, or Nix's if there is none (macOS's /usr/bin/git is only a stub
# until the Command Line Tools are installed)
git_cmd() {
  if have git && { [[ $OS != mac ]] || xcode-select -p >/dev/null 2>&1; }; then
    git "$@"
  else
    nix_cmd run nixpkgs#git -- "$@"
  fi
}

gh_cmd() {
  if have gh; then gh "$@"; else nix_cmd run nixpkgs#gh -- "$@"; fi
}

brew_path() {
  local b
  for b in "$(command -v brew 2>/dev/null || true)" /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -n $b && -x $b ]]; then printf '%s' "$b"; return 0; fi
  done
  return 1
}

# brew, also right after its installer ran (it isn't on PATH until a new shell)
brew_cmd() {
  local b
  b=$(brew_path) || die "Homebrew isn't installed"
  "$b" "$@"
}

# brew_ready: brew is there (or would be, in a dry run); warns if not
brew_ready() {
  if brew_path >/dev/null || (( DRY_RUN )); then return 0; fi
  warn "Homebrew isn't installed, so this is skipped"
  return 1
}

# mac_has PATH...: one of these exists, in /Applications, ~/Applications,
# ~/Library/Fonts or /Library/Fonts
mac_has() {
  local f dir
  for f in "$@"; do
    for dir in /Applications "$HOME/Applications" "$HOME/Library/Fonts" /Library/Fonts; do
      [[ -e $dir/$f ]] && return 0
    done
  done
  return 1
}

# fedora_repo ID URL: add a vendor's .repo file, unless a repo with that
# id is already set up (dnf5 syntax: Fedora 41 and later)
fedora_repo() {
  local id=$1 url=$2
  if grep -qsF "[$id]" "$YUM_REPOS"/*.repo; then return 0; fi
  # A repo with no build for this release breaks every later dnf command
  # (dnf5 doesn't skip unavailable repos), so check before adding it
  local rel base
  rel=$(rpm -E %fedora)
  base=$(curl -fsSL "$url" 2>/dev/null | sed -n 's/^baseurl=//p' | head -n 1)
  base=${base//\$releasever/$rel}
  base=${base//\$basearch/$(uname -m)}
  if [[ -n $base ]] && ! curl -fsI "${base%/}/repodata/repomd.xml" >/dev/null 2>&1; then
    warn "$id has no packages for Fedora $rel ($base); not adding it"
    return 1
  fi
  rpm -q dnf5-plugins >/dev/null 2>&1 || run sudo dnf install -y dnf5-plugins
  run sudo dnf config-manager addrepo --from-repofile="$url"
}

# run_installer URL SHELL: download a vendor's install script, then run it
# (from a file, so a cut-off download can't run half a script)
run_installer() {
  local url=$1 shell=$2 file rc=0
  if (( DRY_RUN )); then
    say "  would run: the installer from $url"
    return 0
  fi
  file=$(mktemp)
  curl -fsSL "$url" -o "$file" || { rm -f "$file"; return 1; }
  "$shell" "$file" || rc=$?
  rm -f "$file"
  return "$rc"
}

gh_signed_in() { gh_cmd auth status >/dev/null 2>&1; }

# Write TEXT to FILE unless it already says exactly that
write_file() {
  local file=$1 text=$2
  if [[ -f $file && "$(cat "$file")" == "$text" ]]; then
    say "$(pretty "$file") is up to date"
  elif (( DRY_RUN )); then
    say "  would write $(pretty "$file"): $text"
  else
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$text" >"$file"
    say "wrote $(pretty "$file")"
  fi
}

# ---------------------------------------------------------------- steps

usage() {
  sed -n '2,10s/^# \{0,1\}//p' "${BASH_SOURCE[0]:-}" 2>/dev/null ||
    say "usage: install.sh [--yes] [--dry-run]"
}

parse_args() {
  while (( $# )); do
    case $1 in
      -y|--yes) YES=1 ;;
      -n|--dry-run) DRY_RUN=1 ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
  done
  (( EUID != 0 )) || die "run this as your normal user; it uses sudo where needed"
  if (( ! YES )) && ! { : </dev/tty; } 2>/dev/null; then
    warn "no terminal to ask questions on, so taking every default (like --yes)"
    YES=1
  fi
  if (( DRY_RUN )); then say "Dry run: nothing will be changed."; fi
}

detect_system() {
  step "System"
  ARCH=$(uname -m)
  if [[ $ARCH == arm64 ]]; then ARCH=aarch64; fi   # macOS calls it arm64
  case $(uname -s) in
    Darwin)
      OS=mac
      DISTRO=macos
      say "macOS $(sw_vers -productVersion) on $ARCH"
      ;;
    Linux)
      OS=linux
      # shellcheck disable=SC1091
      local id like
      id=$( . /etc/os-release 2>/dev/null && printf '%s' "${ID:-unknown}") || id=unknown
      like=$( . /etc/os-release 2>/dev/null && printf '%s' "${ID_LIKE:-}") || like=""
      # Fedora remixes (Asahi: ID=fedora-asahi-remix, ID_LIKE=fedora) are Fedora here
      case " $id $like " in
        *" fedora "*) DISTRO=fedora ;;
        *) DISTRO=$id ;;
      esac
      say "Linux ($id) on $ARCH"
      case $ARCH in
        x86_64|aarch64) ;;
        *) die "no configuration for $ARCH (only x86_64 and aarch64)" ;;
      esac
      ;;
    *) die "unsupported system: $(uname -s)" ;;
  esac
}

# Homebrew and a working git need the compilers and headers in here
xcode_tools() {
  [[ $OS == mac ]] || return 0
  step "Xcode Command Line Tools"
  if xcode-select -p >/dev/null 2>&1; then
    say "found them in $(xcode-select -p)"
    return
  fi
  if (( DRY_RUN )); then
    say "  would run: xcode-select --install, then wait until they're installed"
    installed "Xcode Command Line Tools"
    return
  fi
  xcode-select --install >/dev/null 2>&1 || true
  say "A window asks to install the Command Line Tools: click Install."
  say "Waiting for it to finish (a few minutes)..."
  until xcode-select -p >/dev/null 2>&1; do sleep 5; done
  installed "Xcode Command Line Tools"
}

stop_sudo_keepalive() {
  if [[ -n $SUDO_KEEPALIVE_PID ]]; then kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; fi
}

# One password prompt for the whole run. sudo forgets it after a few
# minutes and the first Nix build takes longer, so refresh it until we exit.
sudo_once() {
  step "Administrator rights"
  if (( DRY_RUN )); then
    say "  would run: sudo -v, and keep it fresh in the background until the end"
    return
  fi
  say "Some steps install system software, so sudo asks for your password once, here."
  # sudo -v asks for a password even under a NOPASSWD rule when another
  # rule (like %wheel) still wants one, so try without asking first
  sudo -n true 2>/dev/null || sudo -v || die "this needs sudo (an administrator account)"
  # Stops by itself if this script is gone or sudo stops accepting -n
  while sleep 50; do
    kill -0 "$$" 2>/dev/null || exit 0
    sudo -n true 2>/dev/null || exit 0
  done >/dev/null 2>&1 &
  SUDO_KEEPALIVE_PID=$!
  trap stop_sudo_keepalive EXIT
}

# Meant for a fresh install, where the packages are months old
system_update() {
  [[ $DISTRO == fedora ]] || return 0
  step "System update"
  if confirm "Update the system first (dnf upgrade --refresh)?" y; then
    run sudo dnf upgrade --refresh -y
  fi
}

load_nix() {
  local profile=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
  if ! have nix && [[ -r $profile ]]; then
    set +u
    # shellcheck disable=SC1090
    . "$profile"
    set -u
  fi
}

ensure_nix() {
  step "Nix"
  load_nix
  if have nix; then
    say "found $(nix --version)"
    return
  fi
  confirm "Nix is not installed. Install it now (Determinate Systems installer, uses sudo)?" y ||
    die "Nix is needed for everything else here"
  if (( DRY_RUN )); then
    say "  would run: the installer from https://install.determinate.systems/nix (install --no-confirm)"
    return
  fi
  local installer
  installer=$(mktemp)
  curl --proto '=https' --tlsv1.2 -sSfL https://install.determinate.systems/nix -o "$installer"
  # Already confirmed above, so the installer needn't ask again
  sh "$installer" install --no-confirm
  rm -f "$installer"
  load_nix
  have nix || die "Nix was installed but isn't on PATH; open a new terminal and run this again"
}

ensure_homebrew() {
  [[ $OS == mac ]] || return 0
  step "Homebrew"
  if have brew || [[ -x /opt/homebrew/bin/brew || -x /usr/local/bin/brew ]]; then
    say "found Homebrew"
    return
  fi
  confirm "Homebrew is not installed (nix-darwin uses it for a few apps). Install it now?" y || {
    warn "skipped; the switch will fail if the config lists Homebrew apps"
    return
  }
  if (( DRY_RUN )); then
    say "  would run: the installer from https://github.com/Homebrew/install"
    return
  fi
  local installer
  installer=$(mktemp)
  curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$installer"
  sudo -v                 # ask for the password here, then let it run unattended
  NONINTERACTIVE=1 /bin/bash "$installer"
  rm -f "$installer"
}

same_repo() {
  local a=${1%.git} b=${2%.git}
  [[ ${a##*[:/]github.com[:/]} == "${b##*[:/]github.com[:/]}" ]]
}

find_repo() {
  step "Dotfiles repo"
  # Run from a clone: use it where it is
  local src=${BASH_SOURCE[0]:-}
  if [[ -n $src && -f $src ]]; then
    local dir
    dir=$(cd "$(dirname "$src")" && pwd)
    if [[ -f $dir/flake.nix ]]; then
      DOTFILES=$dir
      REPO_READY=1
      say "using $(pretty "$DOTFILES")"
      if [[ $DOTFILES != "$DEFAULT_DIR" ]]; then
        warn "rebuild looks in ~/dotfiles; move the clone there or add 'export DOTFILES=$DOTFILES' to ~/.zshrc.local"
      fi
      return
    fi
  fi

  # Piped from curl: clone to ~/dotfiles, or reuse an earlier clone
  DOTFILES=$DEFAULT_DIR
  if [[ -d $DOTFILES/.git ]]; then
    local url
    url=$(git_cmd -C "$DOTFILES" remote get-url origin 2>/dev/null || true)
    same_repo "$url" "$REPO_URL" ||
      die "$(pretty "$DOTFILES") is another repo ($url). Move it away and run this again."
    REPO_READY=1
    say "using the existing clone in $(pretty "$DOTFILES")"
  elif [[ -e $DOTFILES ]]; then
    die "$(pretty "$DOTFILES") exists but isn't a git clone. Move it away and run this again."
  else
    run git_cmd clone "$REPO_URL" "$DOTFILES"
    (( DRY_RUN )) || REPO_READY=1
  fi
}

# Machines with a configuration of their own (hosts/*.nix: keys, hardware),
# by their device-tree "compatible" string: "compatible|target|name"
MACHINES=(
  "apple,j313|macbook-air-m1|MacBook Air (M1, 2020)"
)

# The flake target for this machine's own config, if it has one
machine_target() {
  local dt=/proc/device-tree/compatible entry compat target name
  [[ -r $dt ]] || return 1
  for entry in "${MACHINES[@]}"; do
    IFS='|' read -r compat target name <<<"$entry"
    if tr '\0' '\n' <"$dt" | grep -Fxq "$compat"; then
      say "this is a $name: using its own configuration ($target)" >&2
      printf '%s' "$target"
      return 0
    fi
  done
  return 1
}

# Linux on an Apple silicon Mac (Asahi): Fn is in the bottom-left corner,
# where a PC keyboard has Control. The kernel's hid_apple driver can swap
# the two (Fn never reaches sway, so only the driver can).
HID_APPLE_CONF=/etc/modprobe.d/hid_apple-swap-fn-ctrl.conf
HID_APPLE_SWAP=/sys/module/hid_apple/parameters/swap_fn_leftctrl

apple_keyboard() {
  [[ $OS == linux && -r /proc/device-tree/compatible ]] || return 0
  tr '\0' '\n' </proc/device-tree/compatible | grep -Fxq apple,arm-platform || return 0
  step "Apple keyboard"
  if grep -qs '^options hid_apple .*swap_fn_leftctrl=1' /etc/modprobe.d/*.conf; then
    say "Fn and left Control are swapped"
    return
  fi
  confirm "Swap Fn and left Control, so Control is in the corner like on a PC?" y || return 0
  # Its own file: modprobe adds up every options line for a module
  if (( DRY_RUN )); then
    say "  would write $HID_APPLE_CONF: options hid_apple swap_fn_leftctrl=1"
  else
    printf 'options hid_apple swap_fn_leftctrl=1\n' | sudo tee "$HID_APPLE_CONF" >/dev/null
  fi
  # Now, without a reboot
  if [[ -e $HID_APPLE_SWAP ]]; then
    run sudo sh -c "echo 1 > $HID_APPLE_SWAP" || warn "couldn't swap them now; they swap after a reboot"
  fi
  # The initramfs loads hid_apple too (for the disk password prompt) with
  # the modprobe.d it was built with, so rebuild it
  if have dracut; then
    run sudo dracut -f || warn "dracut failed; the swap may only start once the system is up"
  fi
  installed "Fn and left Control swapped"
}

# The power key is the Touch ID key, just above Backspace, so it gets hit
# by mistake; logind's default for a press is to power off. A tap sleeps
# instead (swayidle locks first); holding it ~5 seconds still powers off.
LOGIND_POWER_CONF=/etc/systemd/logind.conf.d/power-key.conf
LOGIND_POWER_TEXT='[Login]
HandlePowerKey=suspend
HandlePowerKeyLongPress=poweroff'

apple_power_key() {
  [[ $OS == linux && -r /proc/device-tree/compatible ]] || return 0
  tr '\0' '\n' </proc/device-tree/compatible | grep -Fxq apple,arm-platform || return 0
  step "Power key"
  if [[ -f $LOGIND_POWER_CONF && "$(cat "$LOGIND_POWER_CONF")" == "$LOGIND_POWER_TEXT" ]]; then
    say "a tap of the power key sleeps; holding it powers off"
    return
  fi
  if (( DRY_RUN )); then
    say "  would write $LOGIND_POWER_CONF: $LOGIND_POWER_TEXT"
    return
  fi
  sudo mkdir -p "$(dirname "$LOGIND_POWER_CONF")"
  printf '%s\n' "$LOGIND_POWER_TEXT" | sudo tee "$LOGIND_POWER_CONF" >/dev/null
  # A reload rereads logind.conf without ending anyone's session
  run sudo systemctl reload systemd-logind || warn "couldn't reload logind; the power key changes after a reboot"
  installed "power key: tap sleeps, hold powers off"
}

choose_desktop() {
  if [[ $OS == mac ]]; then
    TARGET=mac
    return
  fi
  step "Desktop"
  local default=n machine
  if have sway || [[ $DISTRO == fedora ]]; then default=y; fi
  if confirm "Set up the sway desktop (sway, waybar, mako, fuzzel)?" "$default"; then
    TARGET=$ARCH-linux-desktop
    if machine=$(machine_target); then TARGET=$machine; fi
    desktop_packages
  else
    TARGET=$ARCH-linux
  fi
  say "configuration: $TARGET"
}

# The desktop apps come from the distro (they need its GPU drivers and PAM);
# the config only writes their settings
desktop_packages() {
  local pair cmd pkg missing_cmds=() missing_pkgs=()
  for pair in "${DESKTOP_NEEDS[@]}"; do
    cmd=${pair%%:*}
    pkg=${pair#*:}
    if ! have "$cmd"; then
      missing_cmds+=("$cmd")
      missing_pkgs+=("$pkg")
    fi
  done
  if [[ $DISTRO == fedora ]] && ! rpm -q "$DESKTOP_FONT_PKG" >/dev/null 2>&1; then
    missing_pkgs+=("$DESKTOP_FONT_PKG")
  fi

  if (( ${#missing_pkgs[@]} == 0 )); then
    say "all desktop apps are installed"
  elif [[ $DISTRO == fedora ]]; then
    say "missing: ${missing_pkgs[*]}"
    if confirm "Install them with dnf?" y; then
      run sudo dnf install -y "${missing_pkgs[@]}"
    fi
  else
    say "Install these with your package manager (the config expects them):"
    say "  ${missing_cmds[*]:-} (and the JetBrains Mono font)"
  fi
}

# Compilers, clangd, TeX and a PDF viewer: what nvim's plugins shell out to
dev_tools() {
  step "Developer tools"
  if [[ $DISTRO == fedora ]]; then
    dev_tools_fedora
  elif [[ $OS == mac ]]; then
    dev_tools_mac
  else
    say "Install these with your package manager (nvim uses them):"
    say "  a C/C++ compiler, make, gdb, clangd, unzip, wl-clipboard, zathura,"
    say "  and TeX Live with latexmk and xelatex"
  fi
  mermaid_cli
}

dev_tools_fedora() {
  local pkg missing=()
  for pkg in "${FEDORA_DEV_PKGS[@]}"; do
    rpm -q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
  done
  if (( ${#missing[@]} == 0 )); then
    say "all installed"
  else
    say "missing: ${missing[*]}"
    if confirm "Install the compilers, clangd, TeX and PDF viewer nvim uses (dnf)?" y; then
      run sudo dnf install -y "${missing[@]}"
      installed "developer tools: ${#missing[@]} packages (compilers, clangd, TeX, zathura)"
    fi
  fi
  # Fedora's texlive doesn't always build the font maps; without them every
  # PDF falls back to slow, blurry bitmap fonts
  if have kpsewhich && ! kpsewhich pdftex.map >/dev/null 2>&1; then
    run sudo updmap-sys
  fi
}

# The compilers and clangd came with the Command Line Tools
dev_tools_mac() {
  local casks=() tex=() pkg have_pkgs=""
  [[ -x $MAC_TLMGR ]] || casks+=(basictex)
  mac_has Skim.app || casks+=(skim)
  mac_has LiberationSans-Regular.ttf || casks+=(font-liberation)
  mac_has AdwaitaMono-Regular.ttf || casks+=(font-adwaita)
  if (( ${#casks[@]} )); then
    say "missing: ${casks[*]}"
    if confirm "Install TeX (BasicTeX), the Skim PDF viewer and markdown-pdf's fonts (Homebrew)?" y && brew_ready; then
      if run brew_cmd install --cask "${casks[@]}"; then
        installed "${casks[*]} (Homebrew casks)"
      else
        warn "brew install failed; carrying on"
      fi
    fi
  else
    say "TeX, Skim and the fonts are installed"
  fi

  [[ -x $MAC_TLMGR ]] || (( DRY_RUN )) || return 0
  if [[ -x $MAC_TLMGR ]]; then
    have_pkgs=$("$MAC_TLMGR" info --only-installed --data name 2>/dev/null || true)
  fi
  for pkg in "${MAC_TEX_PKGS[@]}"; do
    printf '%s\n' "$have_pkgs" | grep -Fxq "$pkg" || tex+=("$pkg")
  done
  (( ${#tex[@]} )) || return 0
  say "LaTeX packages missing: ${tex[*]}"
  if confirm "Install them with tlmgr?" y; then
    # BasicTeX's tlmgr refuses to install until it has updated itself
    run sudo "$MAC_TLMGR" update --self || true
    if run sudo "$MAC_TLMGR" install "${tex[@]}"; then
      installed "LaTeX packages: ${tex[*]}"
    else
      warn "tlmgr install failed; carrying on"
    fi
  fi
}

# mmdc renders ```mermaid fences in markdown PDFs. Through Nix's node (the
# config's own), into ~/.local, which is on PATH.
mermaid_cli() {
  if have mmdc || [[ -x $HOME/.local/bin/mmdc ]]; then
    say "mermaid-cli is installed"
    return
  fi
  confirm "Install mermaid-cli for diagrams in markdown PDFs? (npm; it downloads a Chromium)" n || return 0
  if run nix_cmd shell nixpkgs#nodejs -c npm install -g --prefix "$HOME/.local" @mermaid-js/mermaid-cli; then
    installed "mermaid-cli (mmdc)"
  else
    warn "mermaid-cli failed to install; markdown PDFs show diagrams as code"
  fi
}

# Paths in $HOME the configuration writes, one per line
managed_paths() {
  local attr list=""
  if [[ $OS == mac ]]; then
    attr="darwinConfigurations.mac.config.home-manager.users.${SUDO_USER:-$USER}.home.file"
  else
    attr="homeConfigurations.$TARGET.config.home.file"
  fi
  if (( REPO_READY )); then
    list=$(nix_cmd eval --impure --raw "$DOTFILES#$attr" --apply \
      'fs: builtins.concatStringsSep "\n" (map (f: f.target) (builtins.filter (f: f.enable) (builtins.attrValues fs)))' \
      2>/dev/null) || list=""
  fi
  if [[ -n $list ]]; then
    printf '%s\n' "$list"
  else
    printf '%s\n' "${FALLBACK_PATHS[@]}"
  fi
}

# Symlinks on the way to each managed path that don't point into the Nix
# store: stow-style links. home-manager backs up plain files, but it would
# write straight through a linked directory into whatever it points at.
old_links() {
  local rel path part found=""
  while IFS= read -r rel; do
    rel=${rel#./}
    rel=${rel#"$HOME"/}
    [[ -n $rel ]] || continue
    path=$HOME
    while IFS= read -r part; do
      [[ -n $part ]] || continue
      path=$path/$part
      if [[ -L $path ]]; then
        case $(readlink "$path") in
          /nix/store/*) ;;
          *) printf '%s\n' "$found" | grep -Fxq "$path" || found=$found$path$'\n' ;;
        esac
        break
      fi
      [[ -e $path ]] || break
    done < <(printf '%s\n' "$rel" | tr '/' '\n')
  done < <(managed_paths; printf '%s\n' "${SUPERSEDED[@]}")
  printf '%s' "$found"
}

remove_old_links() {
  step "Old dotfiles"
  local links link keep=() remove=()
  links=$(old_links)
  if [[ -z $links ]]; then
    say "no old symlinks in the way"
    return
  fi
  while IFS= read -r link; do
    [[ -n $link ]] || continue
    case $link in
      "$HOME/.config"|"$HOME/.local"|"$HOME/.local/share"|"$HOME/.cache") keep+=("$link") ;;
      *) remove+=("$link") ;;
    esac
  done <<<"$links"

  if (( ${#keep[@]} )); then
    for link in "${keep[@]}"; do
      warn "$(pretty "$link") is a symlink to $(readlink "$link"); not touching it, but files will be written through it"
    done
  fi
  (( ${#remove[@]} )) || return 0

  say "These are symlinks from an earlier setup (stow or similar):"
  for link in "${remove[@]}"; do
    say "  $(pretty "$link") -> $(readlink "$link")"
  done
  if confirm "Remove these links? (only the links; what they point to stays)" y; then
    for link in "${remove[@]}"; do
      run rm "$link"
    done
  else
    warn "kept; home-manager will write through the linked directories"
  fi
}

# Plain files at the old locations: git and tmux would still read them
move_superseded() {
  local rel file
  for rel in "${SUPERSEDED[@]}"; do
    file=$HOME/$rel
    [[ -f $file && ! -L $file ]] || continue
    say "$(pretty "$file") is replaced by the new config but would still be read"
    if confirm "Rename it to $(pretty "$file").$BACKUP_EXT?" y; then
      run mv "$file" "$file.$BACKUP_EXT"
    fi
  done
}

github_login() {
  step "GitHub"
  if gh_signed_in; then
    say "gh is signed in"
    return
  fi
  if (( YES )); then
    say "gh is not signed in; skipped (it asks its own questions). Later: gh auth login"
    return
  fi
  if confirm "Sign in to GitHub with gh? (git push over https, and your name and email below)" y; then
    if (( DRY_RUN )); then
      run gh auth login --git-protocol https
    else
      gh_cmd auth login --git-protocol https </dev/tty || warn "gh auth login failed; carrying on"
    fi
  fi
}

git_identity() {
  step "Git name and email"
  local file=$HOME/.config/git/config.local name="" email="" login="" id="" ghname=""
  # 1. an earlier run   2. GitHub   3. the git config already there
  if [[ -f $file ]]; then
    name=$(git_cmd config -f "$file" user.name 2>/dev/null || true)
    email=$(git_cmd config -f "$file" user.email 2>/dev/null || true)
  fi
  if [[ -z $name || -z $email ]] && gh_signed_in; then
    IFS=$'\t' read -r login id ghname < <(
      gh_cmd api user --jq '[.login, (.id|tostring), (.name // "")] | @tsv' 2>/dev/null || true
    ) || true
    if [[ -n $login ]]; then
      [[ -n $name ]] || name=${ghname:-$login}
      [[ -n $email ]] || email=$id+$login@users.noreply.github.com
    fi
  fi
  [[ -n $name ]] || name=$(git_cmd config --global user.name 2>/dev/null || true)
  [[ -n $email ]] || email=$(git_cmd config --global user.email 2>/dev/null || true)

  ask GIT_NAME "Your name for git commits" "$name"
  ask GIT_EMAIL "Your email for git commits" "$email"
  if [[ -z $GIT_NAME || -z $GIT_EMAIL ]]; then
    warn "no name or email; skipped. Set them later in $(pretty "$file")"
    return
  fi

  local cur_name cur_email
  cur_name=$(git_cmd config -f "$file" user.name 2>/dev/null || true)
  cur_email=$(git_cmd config -f "$file" user.email 2>/dev/null || true)
  if [[ $cur_name == "$GIT_NAME" && $cur_email == "$GIT_EMAIL" ]]; then
    say "$(pretty "$file") is up to date"
    return
  fi
  (( DRY_RUN )) || mkdir -p "$(dirname "$file")"
  run git_cmd config -f "$file" user.name "$GIT_NAME"
  run git_cmd config -f "$file" user.email "$GIT_EMAIL"
}

device_name() {
  step "Device name"
  local current new
  if [[ $OS == mac ]]; then
    current=$(scutil --get ComputerName 2>/dev/null || hostname)
  else
    current=$(hostnamectl hostname 2>/dev/null || uname -n)
  fi
  ask new "Name for this computer" "$current"
  if [[ $new == "$current" ]]; then
    say "unchanged"
    return
  fi
  if [[ $OS == mac ]]; then
    # LocalHostName (name.local) allows only letters, digits and hyphens
    local host
    host=$(printf '%s' "$new" | tr -c 'A-Za-z0-9-' '-')
    run sudo scutil --set ComputerName "$new"
    run sudo scutil --set LocalHostName "$host"
    run sudo scutil --set HostName "$host"
  elif have hostnamectl; then
    run sudo hostnamectl set-hostname "$new"
  else
    warn "no hostnamectl here; set the hostname yourself"
  fi
}

save_target() {
  step "Configuration"
  write_file "$HOME/.config/dotfiles/target" "$TARGET"
}

first_switch() {
  step "Apply the configuration"
  if (( ! REPO_READY )) && (( ! DRY_RUN )); then
    die "no repo in $(pretty "$DOTFILES")"
  fi
  if [[ $OS == mac ]]; then
    if (( REPO_READY )) &&
      [[ $(nix_cmd eval --impure "$DOTFILES#darwinConfigurations" --apply 'c: c ? mac' 2>/dev/null) != true ]]; then
      die "$(pretty "$DOTFILES") has no darwinConfigurations.mac yet"
    fi
    # nix-darwin as pinned in flake.lock, not whatever the registry points at
    run sudo "$(command -v nix)" "${NIX_FLAGS[@]}" run --inputs-from "$DOTFILES" nix-darwin -- switch --impure --flake "$DOTFILES#mac"
    return
  fi

  local installable="$DOTFILES#homeConfigurations.$TARGET.activationPackage" out
  if (( DRY_RUN )); then
    run nix build --impure --no-link --print-out-paths "$installable"
    say "  would run: HOME_MANAGER_BACKUP_EXT=$BACKUP_EXT <result>/activate"
    return
  fi
  say "building $TARGET (the first time downloads a lot)..."
  out=$(nix_cmd build --impure --no-link --print-out-paths "$installable")
  # Files in the way are renamed to *.before-home-manager, not overwritten
  HOME_MANAGER_BACKUP_EXT=$BACKUP_EXT "$out/activate"
}

tailscale_up() {
  tailscale status --json 2>/dev/null | grep -q '"BackendState": *"Running"'
}

# Joins the user's own tailnet: they log in through the link tailscale prints
setup_tailscale() {
  step "Tailscale"
  if [[ $OS == mac ]]; then
    tailscale_mac
    return
  fi
  if have tailscale; then
    say "found tailscale $(tailscale version 2>/dev/null | head -n 1)"
  else
    confirm "Install Tailscale (a private network between your devices)?" y || return 0
    if [[ $DISTRO == fedora ]]; then
      fedora_repo tailscale-stable https://pkgs.tailscale.com/stable/fedora/tailscale.repo || { warn "Tailscale skipped"; return 0; }
      run sudo dnf install -y tailscale || { warn "Tailscale failed to install"; return 0; }
    else
      run_installer https://tailscale.com/install.sh sh || { warn "Tailscale failed to install"; return 0; }
    fi
    installed "Tailscale"
  fi
  if have systemctl && ! systemctl is-enabled --quiet tailscaled 2>/dev/null; then
    run sudo systemctl enable --now tailscaled
  fi
  if tailscale_up; then
    say "logged in"
    return
  fi
  # --operator lets this user run tailscale without sudo from now on
  local later="Tailscale: run \`sudo tailscale up --operator=$USER\` and open the link it prints"
  if (( YES )); then
    say "not logged in; skipped (it waits for you to open a link)"
    next_step "$later"
  elif confirm "Log in to Tailscale now? (it prints a link to open in a browser)" y; then
    run sudo tailscale up --operator="$USER" || { warn "tailscale up failed"; next_step "$later"; }
  else
    next_step "$later"
  fi
}

tailscale_mac() {
  # The app, or the CLI and daemon from Homebrew's formula (or Nix): either
  # way it's there, and a second install would run two tailscaleds
  if mac_has Tailscale.app; then
    say "found Tailscale.app"
  elif have tailscale; then
    say "found tailscale $(tailscale version 2>/dev/null | head -n 1) ($(command -v tailscale))"
  else
    confirm "Install Tailscale (a private network between your devices)?" y || return 0
    brew_ready || return 0
    run brew_cmd install --cask tailscale-app || { warn "brew install failed"; return 0; }
    installed "Tailscale"
  fi
  if have tailscale && tailscale_up; then
    say "logged in"
  else
    next_step "Tailscale: open it from Applications and sign in"
  fi
}

claude_code() {
  step "Claude Code"
  if have claude || [[ -x $HOME/.local/bin/claude ]]; then
    say "found claude"
    return
  fi
  confirm "Install Claude Code (Anthropic's native installer, into ~/.local/bin)?" y || return 0
  if run_installer https://claude.ai/install.sh bash; then
    installed "Claude Code"
    next_step "Run \`claude\` to sign in to Claude Code"
  else
    warn "Claude Code failed to install"
  fi
}

# app_installed "name|fedora|command|cask|app"
app_installed() {
  local name fedora cmd cask app id
  IFS='|' read -r name fedora cmd cask app <<<"$1"
  if [[ $OS == mac ]]; then
    mac_has "$app"
    return
  fi
  if [[ -n $cmd ]] && { have "$cmd" || [[ -x $HOME/.local/bin/$cmd ]]; }; then return 0; fi
  id=${fedora#*:}
  case $fedora in
    dnf:*) rpm -q "${id%%:*}" >/dev/null 2>&1 ;;
    flatpak:*) have flatpak && flatpak info "$id" >/dev/null 2>&1 ;;
    *) return 1 ;;
  esac
}

# One question: Enter installs every app not yet installed, numbers leave
# some out
apps() {
  step "Apps"
  if [[ $OS != mac && $DISTRO != fedora ]]; then
    say "app installs are set up for Fedora and macOS only; skipped"
    return
  fi
  # reply, not answer: ask has a local of that name, which would shadow it
  local entry name i=0 todo=() picked=() reply="" word skip
  for entry in "${APPS[@]}"; do
    i=$((i + 1))
    name=${entry%%|*}
    if app_installed "$entry"; then
      say "  $i. $name (installed)"
    else
      say "  $i. $name"
      todo+=("$i")
    fi
  done
  if (( ${#todo[@]} == 0 )); then
    say "all installed"
    return
  fi
  ask reply "Install the ones not installed? Enter for all, n for none, or numbers to leave out (like: 3 5)" y
  case $reply in
    [Nn]*) return ;;
    [Yy]*) reply="" ;;
  esac
  reply=${reply//,/ }
  for i in "${todo[@]}"; do
    skip=0
    for word in $reply; do
      if [[ $word == "$i" ]]; then skip=1; fi
    done
    (( skip )) || picked+=("${APPS[i - 1]}")
  done
  if (( ${#picked[@]} == 0 )); then
    say "nothing to install"
    return
  fi
  if [[ $OS == mac ]]; then
    apps_mac "${picked[@]}"
  else
    apps_fedora "${picked[@]}"
  fi
}

apps_mac() {
  brew_ready || return 0
  local entry name fedora cmd cask app
  for entry in "$@"; do
    IFS='|' read -r name fedora cmd cask app <<<"$entry"
    if run brew_cmd install --cask "$cask"; then
      installed "$name"
    else
      warn "$name failed to install; carrying on"
    fi
  done
}

apps_fedora() {
  local entry name fedora cmd cask app id repo pkgs=() names=() flatpaks=() fnames=()
  for entry in "$@"; do
    IFS='|' read -r name fedora cmd cask app <<<"$entry"
    id=${fedora#*:}
    case $fedora in
      dnf:*:*)
        repo=${id#*:}
        apps_fedora_repo "$repo" || { warn "skipping $name"; continue; }
        pkgs+=("${id%%:*}")
        names+=("$name")
        ;;
      dnf:*) pkgs+=("$id"); names+=("$name") ;;
      flatpak:*) flatpaks+=("$id"); fnames+=("$name") ;;
    esac
  done
  if (( ${#pkgs[@]} )); then
    if run sudo dnf install -y "${pkgs[@]}"; then
      installed "$(join "${names[@]}")"
    else
      warn "dnf failed to install $(join "${names[@]}"); carrying on"
    fi
  fi
  if (( ${#flatpaks[@]} )); then
    have flatpak || run sudo dnf install -y flatpak
    run sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    # Fedora can ship Flathub filtered down to a few apps (Spotify and Zoom
    # aren't in it); lift the filter so the full catalogue installs
    if flatpak remotes --columns=name,filter 2>/dev/null | awk '$1 == "flathub" && $2 != "-" && $2 != "" { found = 1 } END { exit !found }'; then
      run sudo flatpak remote-modify --no-filter flathub
    fi
    # One at a time, so one missing app doesn't stop the rest. Several apps
    # (Spotify, Zoom, Parsec) are built for x86_64 only.
    local i
    for i in "${!flatpaks[@]}"; do
      if ! (( DRY_RUN )) && ! flatpak remote-info flathub "${flatpaks[i]}" >/dev/null 2>&1; then
        warn "${fnames[i]} isn't on Flathub for $(uname -m); skipped"
        continue
      fi
      if run sudo flatpak install -y --noninteractive flathub "${flatpaks[i]}"; then
        installed "${fnames[i]} (Flathub)"
      else
        warn "flatpak failed to install ${fnames[i]}; carrying on"
      fi
    done
  fi
}

# The repos some apps need, added only when one of those apps is picked
apps_fedora_repo() {
  case $1 in
    warp) fedora_repo cloudflare-warp-stable https://pkg.cloudflareclient.com/cloudflare-warp-ascii.repo ;;
  esac
}

login_shell() {
  if [[ $OS == mac ]]; then
    dscl . -read "/Users/$USER" UserShell 2>/dev/null | awk '{print $2}'
  else
    getent passwd "$USER" | cut -d: -f7
  fi
}

zsh_login_shell() {
  step "Login shell"
  local current zsh
  current=$(login_shell || true)
  if [[ $current == */zsh ]]; then
    say "already zsh"
    return
  fi
  # The system's zsh: the config writes zsh's startup files but doesn't install it
  if [[ $OS == mac ]]; then
    zsh=/bin/zsh
  else
    zsh=$(command -v zsh || true)
    if [[ -z $zsh && $DISTRO == fedora ]] && confirm "zsh isn't installed. Install it with dnf?" y; then
      run sudo dnf install -y zsh
      zsh=/usr/bin/zsh
    fi
    if [[ -z $zsh ]]; then
      say "zsh isn't installed; install it with your package manager to use the zsh config"
      return
    fi
  fi
  if confirm "Make zsh your login shell (now ${current:-unknown})?" y; then
    if [[ $OS == mac ]]; then
      run chsh -s "$zsh"
    else
      run sudo usermod --shell "$zsh" "$USER"
    fi
  fi
}

summary() {
  step "Done"
  local item n=1
  if (( DRY_RUN )); then
    say "Dry run: nothing was changed."
  else
    say "  repo:           $(pretty "$DOTFILES")"
    say "  configuration:  $TARGET"
    [[ -z $GIT_NAME ]] || say "  git:            $GIT_NAME <$GIT_EMAIL>"
  fi
  # bash 3.2 with set -u: an empty array can't be expanded, so check first
  if (( ${#INSTALLED[@]} )); then
    say ""
    if (( DRY_RUN )); then say "Would install:"; else say "Installed:"; fi
    for item in "${INSTALLED[@]}"; do say "  - $item"; done
  fi
  say ""
  say "Next:"
  say "  $n. Log out and back in, so the login shell and desktop pick up the config"
  if (( ${#NEXT_STEPS[@]} )); then
    for item in "${NEXT_STEPS[@]}"; do
      n=$((n + 1))
      say "  $n. $item"
    done
  fi
  say ""
  say "From now on: edit the config, then run \`rebuild\`."
}

main() {
  parse_args ${1+"$@"}
  detect_system
  xcode_tools
  sudo_once
  system_update
  ensure_nix
  ensure_homebrew
  find_repo
  dev_tools
  choose_desktop
  apple_keyboard
  apple_power_key
  # Before anything writes into ~/.config, so nothing lands in an old repo
  remove_old_links
  move_superseded
  github_login
  git_identity
  device_name
  save_target
  first_switch
  setup_tailscale
  claude_code
  apps
  zsh_login_shell
  summary
}

# Sourcing the file (for tests) defines the functions without running them
if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
  main ${1+"$@"}   # bash 3.2 with set -u: "$@" alone fails when there are no arguments
fi
