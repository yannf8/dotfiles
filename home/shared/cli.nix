# Everyday command-line tools, the same on Linux and the Mac.
# packages.nix has the ones this config itself calls (ripgrep, fd, fzf).
{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
in
{
  home.packages = with pkgs; [
    # system and monitoring
    btop
    htop
    tree
    dua       # interactive disk usage
    jq
    wget      # macOS ships only curl
    rsync     # macOS's is an old 2.6.9 (or openrsync)
    lsof

    # git
    tig
    git-filter-repo
    gitleaks
    shellcheck

    # web and infra
    hugo
    cloudflared
    rclone
    age

    # HTML/CSS to PDF (the cheat sheets). As an application, so its Python
    # stays inside its wrapper instead of landing on PATH.
    (python3Packages.toPythonApplication python3Packages.weasyprint)
  ]
  # strace is Linux-only (dtruss is the Mac's). plocate is left out:
  # Fedora's reads the database its own updatedb timer builds, which a Nix
  # copy earlier on PATH wouldn't find.
  ++ lib.optionals isLinux [ strace ];
}
