# Neovim with the lua config in ./nvim, unchanged. Plugins are managed by
# vim.pack inside nvim, not by Nix.
{ config, lib, pkgs, ... }:
{
  # neovim-unwrapped, not programs.neovim: that module wraps nvim and, with
  # its provider defaults, writes its own nvim/init.lua, which would collide
  # with ours. The unwrapped binary is what dnf/brew ship: nothing injected.
  # Needs 0.12+ for vim.pack.
  home.packages = [ pkgs.neovim-unwrapped ];

  xdg.configFile."nvim/init.lua".source = ./nvim/init.lua;
  xdg.configFile."nvim/lua".source = ./nvim/lua;
  xdg.configFile."nvim/pandoc".source = ./nvim/pandoc;

  # nvim-pack-lock.json is copied in as a normal file, because vim.pack
  # rewrites it when plugins are added or updated. Only seeded when missing
  # (or still a stow/store symlink), so local plugin updates aren't undone.
  # Copy it back into the repo to keep them.
  home.activation.nvimPackLock = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    lock="${config.xdg.configHome}/nvim/nvim-pack-lock.json"
    if [ ! -e "$lock" ] || [ -L "$lock" ]; then
      run rm -f "$lock"
      run install -m 644 "${./nvim/nvim-pack-lock.json}" "$lock"
    fi
  '';
}
