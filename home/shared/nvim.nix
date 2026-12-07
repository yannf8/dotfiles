# Neovim with the lua config in ./nvim, unchanged. Plugins are managed by
# vim.pack inside nvim, not by Nix.
{ config, lib, pkgs, ... }:
{
  # neovim-unwrapped, not programs.neovim: that module wraps nvim and, with
  # its provider defaults, writes its own nvim/init.lua, which would collide
  # with ours. The unwrapped binary is what dnf/brew ship: nothing injected.
  # Needs 0.12+ for vim.pack.
  home.packages = with pkgs; [
    neovim-unwrapped

    # Programs the config shells out to: small CLIs, same version on both OSes
    tree-sitter   # nvim-treesitter (main branch) builds parsers with the CLI
    nodejs        # Mason installs ts_ls, eslint and prettierd through npm
    pandoc        # markdown-pdf preview (<leader>m...), pandoc/mermaid.lua
    # ripgrep and fd (telescope) come from packages.nix
  ];

  # Left to the system, because they're big or tied to the OS:
  # - C compiler + make: telescope-fzf-native, LuaSnip jsregexp, and the
  #   tree-sitter CLI compiling parsers (Fedora gcc/make, Xcode CLT on the Mac)
  # - TeX (latexmk, xelatex, kpsewhich): texlive on Fedora, MacTeX on the Mac
  # - PDF viewer: zathura (dnf); the config falls back to okular, then xdg-open
  # - mmdc (npm -g @mermaid-js/mermaid-cli): it drives a Chromium
  # - clangd: Fedora's clang-tools-extra (Mason has no linux-arm64 build)
  # - git, curl, unzip, tar, gzip for vim.pack and Mason; ssh for
  #   live-share; wl-copy on Linux for the clipboard

  # live-share loads libcrypto through LuaJIT's FFI. A Nix-built nvim can't
  # load the system one (Nix's loader skips /usr/lib64, and Fedora's
  # libcrypto needs Fedora's libz), so point it at Nix's openssl.
  home.sessionVariables.NVIM_LIVESHARE_LIBCRYPTO =
    "${pkgs.openssl.out}/lib/libcrypto${pkgs.stdenv.hostPlatform.extensions.sharedLibrary}";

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
