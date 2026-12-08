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

    # Rust: rustup's cargo, rustc, rustfmt etc. proxies, with toolchains in
    # ~/.rustup as before. nvim's rust-analyzer comes from nixvim.
    rustup

    # terminal toys, installed on purpose (all tiny)
    cowsay
    figlet
    toilet
    lolcat
    cmatrix
    asciiquarium
  ]
  # strace is Linux-only (dtruss is the Mac's). plocate is left out:
  # Fedora's reads the database its own updatedb timer builds, which a Nix
  # copy earlier on PATH wouldn't find.
  ++ lib.optionals isLinux [ strace ];

  # Where `cargo install` puts things. The official installer's ~/.cargo/env
  # did this before; Nix's rustup doesn't write one.
  home.sessionPath = [ "$HOME/.cargo/bin" ];

  # A new machine gets the stable toolchain on its first rebuild, so cargo
  # works without a `rustup default stable` first. Machines that already
  # have one are left alone; offline, it only warns.
  home.activation.rustToolchain = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ! ${pkgs.rustup}/bin/rustup default >/dev/null 2>&1; then
      run ${pkgs.rustup}/bin/rustup default stable \
        || warnEcho "rustup: couldn't install the stable toolchain; run 'rustup default stable' later"
    fi
  '';
}
