# Neovim, written in Nix with nixvim (https://github.com/nix-community/nixvim).
#
# nixvim's home-manager module is imported by homeModules.default in flake.nix.
# It started life as kickstart.nvim, so the sections below follow kickstart's
# order. Plugins, treesitter grammars and language servers come from nixpkgs,
# pinned by flake.lock: no vim.pack, no Mason, nothing downloaded when Neovim
# starts. `nix flake update nixvim` and `rebuild` to update them.
#
# Left to the system, because they're big or tied to the OS (install.sh
# installs them):
# - clangd: Fedora's clang-tools-extra; on the Mac, a wrapper around
#   `xcrun clangd` (home/darwin), so `package = null` below
# - TeX (latexmk, xelatex, kpsewhich): texlive on Fedora, BasicTeX on the Mac
# - PDF viewer: zathura (dnf) or Skim (Mac); see the vimtex viewer Lua below
# - mmdc (npm -g @mermaid-js/mermaid-cli): it drives a Chromium
# - ssh for live-share; wl-copy on Linux for the clipboard
{ lib, pkgs, ... }:
let
  # Prettier handles the whole JS/web family plus Markdown. `prettierd` is a
  # long-lived daemon (fast); `prettier` is the fallback if a project pins its own.
  prettierFiletypes = [
    "javascript"
    "javascriptreact"
    "typescript"
    "typescriptreact"
    "json"
    "jsonc"
    "css"
    "scss"
    "html"
    "yaml"
    "markdown"
    "markdown.mdx"
  ];

  # Filetypes conform formats on every :w. Empty = only format with <leader>f.
  formatOnSave = [ ];

  # Filetypes where another plugin owns highlighting. VimTeX's LaTeX syntax
  # (conceal, math zones, cite/ref groups) is better than the treesitter parser
  # and the two fight over the buffer, so treesitter leaves these alone.
  treesitterSkip = [
    "tex"
    "plaintex"
    "bib"
    "latex"
  ];

  # A normal-mode keymap: map "<leader>x" "<cmd>Foo<cr>" "desc"
  map = key: action: desc: {
    mode = "n";
    inherit key action;
    options.desc = desc;
  };
  luaMap = key: lua: desc: map key { __raw = lua; } desc;
in
{
  # markdown-pdf's renderer (<leader>mp), also handy in the shell
  home.packages = [ pkgs.pandoc ];

  programs.nixvim = {
    enable = true;

    # ============================================================
    # FOUNDATION: leaders, options, basic keymaps, basic autocmds
    # ============================================================

    # Faster startup by caching compiled Lua modules
    luaLoader.enable = true;

    globals = {
      mapleader = " ";
      maplocalleader = " ";
      # Set to true if you have a Nerd Font installed and selected in the terminal
      have_nerd_font = true;
      # Treat ambiguous .tex files as LaTeX, not plain TeX
      tex_flavor = "latex";
    };

    # See `:help option-list`
    opts = {
      number = true;
      relativenumber = true;
      expandtab = true;
      tabstop = 4;
      shiftwidth = 4;
      softtabstop = 4;

      mouse = "a"; # mouse mode, handy for resizing splits
      showmode = false; # already in the statusline
      breakindent = true;
      undofile = true; # undo history survives closing the file

      # Case-insensitive searching UNLESS \C or a capital letter in the search
      ignorecase = true;
      smartcase = true;

      signcolumn = "yes";
      updatetime = 250;
      timeoutlen = 300; # mapped sequence wait time

      splitright = true;
      splitbelow = true;

      # How certain whitespace characters are shown. See `:help 'listchars'`
      list = true;
      listchars = {
        tab = "» ";
        trail = "·";
        nbsp = "␣";
      };

      inccommand = "split"; # preview substitutions live, as you type
      cursorline = true;
      scrolloff = 10;
      confirm = true; # ask to save instead of failing `:q` on unsaved changes
    };

    # Sync clipboard between OS and Neovim. See `:help 'clipboard'`
    clipboard.register = "unnamedplus";

    # See `:help vim.diagnostic.Opts`
    diagnostic.settings = {
      update_in_insert = false;
      severity_sort = true;
      float = {
        border = "rounded";
        source = "if_many";
      };
      underline.severity.min.__raw = "vim.diagnostic.severity.WARN";

      # Can switch between these as you prefer
      virtual_text = true; # text shows up at the end of the line
      virtual_lines = false; # text shows up underneath the line

      # Auto open the float, so you can read the errors when jumping with `[d` and `]d`
      jump.on_jump.__raw = ''
        function(_, bufnr)
          vim.diagnostic.open_float { bufnr = bufnr, scope = 'cursor', focus = false }
        end
      '';
    };

    keymaps = [
      # Clear search highlights with <Esc>. See `:help hlsearch`
      (map "<Esc>" "<cmd>nohlsearch<CR>" "Clear search highlights")
      (luaMap "<leader>q" "vim.diagnostic.setloclist" "Open diagnostic [Q]uickfix list")

      # Exit terminal mode with <Esc><Esc> instead of <C-\><C-n>
      {
        mode = "t";
        key = "<Esc><Esc>";
        action = "<C-\\><C-n>";
        options.desc = "Exit terminal mode";
      }

      # CTRL+<hjkl> to switch between windows. See `:help wincmd`
      (map "<C-h>" "<C-w><C-h>" "Move focus to the left window")
      (map "<C-l>" "<C-w><C-l>" "Move focus to the right window")
      (map "<C-j>" "<C-w><C-j>" "Move focus to the lower window")
      (map "<C-k>" "<C-w><C-k>" "Move focus to the upper window")

      # Telescope searches that need arguments (the plain ones are under
      # plugins.telescope.keymaps)
      (luaMap "<leader>/" ''
        function()
          require('telescope.builtin').current_buffer_fuzzy_find(require('telescope.themes').get_dropdown {
            winblend = 10,
            previewer = false,
          })
        end
      '' "[/] Fuzzily search in current buffer")
      (luaMap "<leader>s/" ''
        function()
          require('telescope.builtin').live_grep { grep_open_files = true, prompt_title = 'Live Grep in Open Files' }
        end
      '' "[S]earch [/] in Open Files")
      (luaMap "<leader>sn" "function() require('telescope.builtin').find_files { cwd = vim.fn.stdpath 'config' } end"
        "[S]earch [N]eovim files"
      )

      # Formatting
      {
        mode = [
          "n"
          "v"
        ];
        key = "<leader>f";
        action.__raw = "function() require('conform').format { async = true } end";
        options.desc = "[F]ormat buffer";
      }

      # Live Share: `<leader>c` for [C]ollab
      (map "<leader>cs" "<cmd>LiveShareHostStart<cr>" "Collab: [S]tart hosting (URL to clipboard)")
      (map "<leader>cq" "<cmd>LiveShareStop<cr>" "Collab: [Q]uit session")
      (map "<leader>cp" "<cmd>LiveSharePeers<cr>" "Collab: list [P]eers")
      (map "<leader>ct" "<cmd>LiveShareTerminal<cr>" "Collab: shared [T]erminal")
      # Joining takes a URL argument, so prompt for it
      (luaMap "<leader>cj" ''
        function()
          vim.ui.input({ prompt = 'Live Share URL: ' }, function(url)
            if url and url ~= "" then vim.cmd('LiveShareJoin ' .. vim.trim(url)) end
          end)
        end
      '' "Collab: [J]oin a session by URL")
    ];

    autoGroups.kickstart-highlight-yank.clear = true;
    autoCmd = [
      # Highlight when yanking (copying) text. Try it with `yap`
      {
        event = "TextYankPost";
        group = "kickstart-highlight-yank";
        desc = "Highlight when yanking (copying) text";
        callback.__raw = "function() vim.hl.on_yank() end";
      }

      # LaTeX buffers: prose settings, `<localleader>lp` live preview, font check
      {
        event = "FileType";
        pattern = [
          "tex"
          "plaintex"
        ];
        group = "custom-vimtex";
        callback.__raw = ''
          function(event)
            -- Prose settings: wrap at the window edge and move by screen line.
            vim.opt_local.wrap = true
            vim.opt_local.linebreak = true
            vim.opt_local.spell = true
            vim.keymap.set({ 'n', 'x' }, 'j', "v:count == 0 ? 'gj' : 'j'", { buffer = event.buf, expr = true })
            vim.keymap.set({ 'n', 'x' }, 'k', "v:count == 0 ? 'gk' : 'k'", { buffer = event.buf, expr = true })

            -- One key to "start the live preview": compile continuously, then show the PDF.
            -- `lp` is unused by VimTeX's own <localleader>l… mappings, so this slots in
            -- alongside them rather than shadowing one.
            --
            -- Do NOT try to sequence this with a timer. `:VimtexView` refuses to run
            -- until the PDF is readable ("Viewer cannot read PDF file!"), and a cold
            -- first build routinely takes longer than any delay you'd care to hardcode.
            -- Instead: if the PDF is already there, show it now; otherwise start the
            -- compiler and let `vimtex_view_automatic` open the viewer when the build
            -- actually lands.
            vim.keymap.set('n', '<localleader>lp', function()
              local state = vim.b.vimtex
              if not state then
                vim.notify('VimTeX has not initialised for this buffer', vim.log.levels.WARN)
                return
              end

              -- VimTeX identifies the "main" document by looking for `\documentclass`.
              -- If it finds none anywhere it falls back to the current file and the
              -- compile then dies with "failed mainfile detection", which reads like a
              -- multi-file project problem and isn't. Say what's actually wrong.
              if state.main_parser == 'fallback current file' then
                vim.notify(
                  'No \\documentclass found — this is a LaTeX fragment, not a document.\n'
                    .. 'Wrap it in \\documentclass{article} … \\begin{document} … \\end{document}.',
                  vim.log.levels.WARN
                )
                return
              end

              local ok, out = pcall(vim.fn.eval, 'b:vimtex.compiler.get_file("pdf")')
              local pdf = (ok and out) or '''

              -- `:VimtexCompile` is a toggle, so only start it when it isn't running.
              local running = select(2, pcall(vim.fn.eval, 'b:vimtex.compiler.is_running()'))
              if running ~= 1 then
                vim.cmd 'VimtexCompile'
              end

              if pdf ~= ''' and vim.fn.filereadable(pdf) == 1 then
                vim.cmd 'VimtexView'
              end
            end, { buffer = event.buf, desc = 'LaTeX: start live [P]review (compile + view)' })

            -- One-time health check: Fedora's texlive packages don't always run
            -- `updmap-sys`, and without `pdftex.map` every build silently falls back to
            -- generating bitmap (pk) fonts -- slow first compiles and fuzzy PDFs.
            if vim.g._custom_texmap_checked == nil and vim.fn.executable 'kpsewhich' == 1 then
              vim.g._custom_texmap_checked = true
              vim.system({ 'kpsewhich', 'pdftex.map' }, { text = true }, function(res)
                if res.code ~= 0 then
                  vim.schedule(function()
                    vim.notify('LaTeX font maps are missing (no pdftex.map).\nRun: sudo updmap-sys', vim.log.levels.WARN)
                  end)
                end
              end)
            end

            -- Label the VimTeX mapping prefix in which-key so `<space>l` is discoverable.
            pcall(function() require('which-key').add { { '<localleader>l', group = '[L]aTeX (VimTeX)', buffer = event.buf } } end)
          end
        '';
      }
    ];
    autoGroups.custom-vimtex.clear = true;

    # ============================================================
    # UI / CORE UX: colorscheme, guess-indent, gitsigns, which-key,
    # todo-comments, mini modules
    # ============================================================

    # `:colorscheme tokyonight-night` switches theme for a session
    colorscheme = "gruvbox";
    colorschemes.gruvbox.enable = true;
    colorschemes.tokyonight = {
      enable = true;
      settings.styles.comments.italic = false;
    };

    plugins.web-devicons.enable = true;

    # Detects and sets the indentation of each file
    plugins.guess-indent.enable = true;

    # Git signs in the gutter. See `:help gitsigns`
    plugins.gitsigns = {
      enable = true;
      settings.signs = {
        add.text = "+";
        change.text = "~";
        delete.text = "_";
        topdelete.text = "‾";
        changedelete.text = "~";
      };
    };

    # Shows pending keybinds
    plugins.which-key = {
      enable = true;
      settings = {
        delay = 0; # ms between pressing a key and opening which-key
        icons.mappings = true; # have_nerd_font
        # Document existing key chains
        spec = [
          {
            __unkeyed-1 = "<leader>s";
            group = "[S]earch";
            mode = [
              "n"
              "v"
            ];
          }
          {
            __unkeyed-1 = "<leader>t";
            group = "[T]oggle";
          }
          {
            __unkeyed-1 = "<leader>h";
            group = "Git [H]unk";
            mode = [
              "n"
              "v"
            ];
          }
          {
            __unkeyed-1 = "gr";
            group = "LSP Actions";
            mode = [ "n" ];
          }
          {
            __unkeyed-1 = "<leader>c";
            group = "[C]ollab (live-share)";
          }
        ];
      };
    };

    # Highlight todo, notes, etc in comments
    plugins.todo-comments = {
      enable = true;
      settings.signs = false;
    };

    # mini.nvim: a collection of small independent modules
    plugins.mini = {
      enable = true;
      modules = {
        # Better Around/Inside textobjects: va) yiiq ci'
        # aa/ii avoid clashing with the built-in incremental selection (Neovim >= 0.12)
        ai = {
          mappings = {
            around_next = "aa";
            inside_next = "ii";
          };
          n_lines = 500;
        };
        # Add/delete/replace surroundings: saiw) sd' sr)'
        surround = { };
        # Simple statusline
        statusline.use_icons = true;
      };
      # Show the cursor location as LINE:COLUMN
      luaConfig.post = ''
        require('mini.statusline').section_location = function() return '%2l:%-2v' end
      '';
    };

    # ============================================================
    # SEARCH & NAVIGATION: Telescope
    # ============================================================
    # In a picker, <c-/> (insert) or ? (normal) lists its keymaps.
    plugins.telescope = {
      enable = true;
      extensions = {
        fzf-native.enable = true;
        ui-select = {
          enable = true;
          settings.__unkeyed-1.__raw = "require('telescope.themes').get_dropdown()";
        };
      };
      keymaps = {
        "<leader>sh" = {
          action = "help_tags";
          options.desc = "[S]earch [H]elp";
        };
        "<leader>sk" = {
          action = "keymaps";
          options.desc = "[S]earch [K]eymaps";
        };
        "<leader>sf" = {
          action = "find_files";
          options.desc = "[S]earch [F]iles";
        };
        "<leader>ss" = {
          action = "builtin";
          options.desc = "[S]earch [S]elect Telescope";
        };
        "<leader>sw" = {
          action = "grep_string";
          mode = [
            "n"
            "v"
          ];
          options.desc = "[S]earch current [W]ord";
        };
        "<leader>sg" = {
          action = "live_grep";
          options.desc = "[S]earch by [G]rep";
        };
        "<leader>sd" = {
          action = "diagnostics";
          options.desc = "[S]earch [D]iagnostics";
        };
        "<leader>sr" = {
          action = "resume";
          options.desc = "[S]earch [R]esume";
        };
        "<leader>s." = {
          action = "oldfiles";
          options.desc = ''[S]earch Recent Files ("." for repeat)'';
        };
        "<leader>sc" = {
          action = "commands";
          options.desc = "[S]earch [C]ommands";
        };
        "<leader><leader>" = {
          action = "buffers";
          options.desc = "[ ] Find existing buffers";
        };
      };
    };

    # ============================================================
    # LSP: servers come from nixpkgs (except clangd), no Mason
    # ============================================================

    # Status updates for LSP
    plugins.fidget.enable = true;

    # Default server configs (cmd, filetypes, root markers)
    plugins.lspconfig.enable = true;

    lsp.servers = {
      # From the system (Xcode on the Mac, clang-tools-extra on Fedora), so it
      # finds the same headers and standard library as the compiler you build with.
      clangd = {
        enable = true;
        package = null;
        # lspconfig's list minus c.doxygen/cpp.doxygen: no filetype by
        # those names exists, and :checkhealth warns about them
        config.filetypes = [ "c" "cpp" "objc" "objcpp" "cuda" ];
      };
      rust_analyzer.enable = true;

      # Completion, go-to-definition and type errors for .js/.jsx/.ts/.tsx.
      # NOTE: plain .js files only get full type diagnostics with `// @ts-check`
      # at the top, or `"checkJs": true` in the project's jsconfig/tsconfig.json.
      ts_ls.enable = true;

      # Linting for JS/TS. Only attaches when the project has an eslint config.
      eslint.enable = true;

      # LaTeX: diagnostics from the build log, completion for commands, labels
      # and citations, document symbols. VimTeX (below) compiles and views.
      texlab.enable = true;

      # Formats Lua
      stylua.enable = true;

      lua_ls = {
        enable = true;
        config = {
          on_init.__raw = ''
            function(client)
              client.server_capabilities.documentFormattingProvider = false -- formatting is done by stylua

              if client.workspace_folders then
                local path = client.workspace_folders[1].name
                if path ~= vim.fn.stdpath 'config' and (vim.uv.fs_stat(path .. '/.luarc.json') or vim.uv.fs_stat(path .. '/.luarc.jsonc')) then return end
              end

              client.config.settings.Lua = vim.tbl_deep_extend('force', client.config.settings.Lua, {
                runtime = {
                  version = 'LuaJIT',
                  path = { 'lua/?.lua', 'lua/?/init.lua' },
                },
                workspace = {
                  checkThirdParty = false,
                  -- NOTE: this is a lot slower and will cause issues when working on your own configuration.
                  --  See https://github.com/neovim/nvim-lspconfig/issues/3189
                  library = vim.tbl_extend('force', vim.api.nvim_get_runtime_file(''', true), {
                    "''${3rd}/luv/library",
                    "''${3rd}/busted/library",
                  }),
                },
              })
            end
          '';
          settings.Lua.format.enable = false; # formatting is done by stylua
        };
      };
    };

    lsp.keymaps =
      let
        telescope = key: picker: desc: {
          inherit key;
          action.__raw = "require('telescope.builtin').${picker}";
          options.desc = desc;
        };
        buf = key: action: desc: {
          inherit key;
          lspBufAction = action;
          options.desc = "LSP: ${desc}";
        };
      in
      [
        (telescope "grr" "lsp_references" "[G]oto [R]eferences")
        (telescope "gri" "lsp_implementations" "[G]oto [I]mplementation")
        (telescope "grd" "lsp_definitions" "[G]oto [D]efinition") # jump back with <C-t>
        (telescope "gO" "lsp_document_symbols" "Open Document Symbols")
        (telescope "gW" "lsp_dynamic_workspace_symbols" "Open Workspace Symbols")
        (telescope "grt" "lsp_type_definitions" "[G]oto [T]ype Definition")
        (buf "grn" "rename" "[R]e[n]ame")
        ((buf "gra" "code_action" "[G]oto Code [A]ction") // { mode = [ "n" "x" ]; })
        # WARN: Declaration, not Definition. In C this takes you to the header.
        (buf "grD" "declaration" "[G]oto [D]eclaration")
      ];

    # Runs with `client` and `bufnr` in scope whenever a server attaches
    lsp.onAttach = ''
      -- Highlight references of the word under the cursor when it rests there for a
      -- little while, and clear them when it moves. See `:help CursorHold`.
      if client:supports_method('textDocument/documentHighlight', bufnr) then
        local highlight_augroup = vim.api.nvim_create_augroup('kickstart-lsp-highlight', { clear = false })
        vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
          buffer = bufnr,
          group = highlight_augroup,
          callback = vim.lsp.buf.document_highlight,
        })

        vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
          buffer = bufnr,
          group = highlight_augroup,
          callback = vim.lsp.buf.clear_references,
        })

        vim.api.nvim_create_autocmd('LspDetach', {
          group = vim.api.nvim_create_augroup('kickstart-lsp-detach', { clear = true }),
          callback = function(event2)
            vim.lsp.buf.clear_references()
            vim.api.nvim_clear_autocmds { group = 'kickstart-lsp-highlight', buffer = event2.buf }
          end,
        })
      end

      -- Toggle inlay hints, if the language server supports them
      if client:supports_method('textDocument/inlayHint', bufnr) then
        vim.keymap.set('n', '<leader>th', function()
          vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = bufnr })
        end, { buffer = bufnr, desc = 'LSP: [T]oggle Inlay [H]ints' })
      end
    '';

    # ============================================================
    # FORMATTING: conform.nvim
    # ============================================================
    plugins.conform-nvim = {
      enable = true;
      settings = {
        notify_on_error = false;
        format_on_save.__raw = ''
          function(bufnr)
            local enabled = { ${lib.concatMapStrings (ft: "['${ft}'] = true, ") formatOnSave}}
            if enabled[vim.bo[bufnr].filetype] then return { timeout_ms = 500 } end
          end
        '';
        # Use the formatters below, else the LSP's formatting
        default_format_opts.lsp_format = "fallback";
        formatters_by_ft =
          lib.genAttrs prettierFiletypes (_: {
            __unkeyed-1 = "prettierd";
            __unkeyed-2 = "prettier";
            stop_after_first = true;
          })
          // {
            # latexindent ships with the TeX distribution
            tex = [ "latexindent" ];
          };
      };
    };

    # ============================================================
    # AUTOCOMPLETE & SNIPPETS: blink.cmp + LuaSnip
    # ============================================================
    plugins.luasnip.enable = true;

    plugins.blink-cmp = {
      enable = true;
      settings = {
        # 'default': <c-y> accepts, <c-space> opens menu/docs, <c-n>/<c-p> select,
        # <c-e> hides, <c-k> toggles signature help. See `:help ins-completion`
        keymap.preset = "default";
        appearance.nerd_font_variant = "mono";
        # <c-space> shows the documentation; set auto_show to show it after a delay
        completion.documentation = {
          auto_show = false;
          auto_show_delay_ms = 500;
        };
        sources.default = [
          "lsp"
          "path"
          "snippets"
        ];
        snippets.preset = "luasnip";
        fuzzy.implementation = "lua";
        signature.enabled = false;
      };
    };

    # ============================================================
    # TREESITTER: every grammar in nixpkgs, prebuilt
    # ============================================================
    plugins.treesitter = {
      enable = true;
      highlight = {
        enable = true;
        disable = treesitterSkip;
      };
      indent = {
        enable = true;
        disable = treesitterSkip;
      };
    };

    # ============================================================
    # LATEX: VimTeX + latexmk continuous compilation + live PDF viewer
    # ============================================================
    # Workflow:
    #   1. Open a .tex file.
    #   2. `<localleader>lp` (that is `<space>lp`) starts `latexmk -pvc` and opens
    #      the PDF once the first build lands. `<space>ll` / `:VimtexCompile` and
    #      `<space>lv` / `:VimtexView` do the two halves separately.
    #   3. From then on every `:w` rebuilds and the viewer reloads itself.
    #
    # Requires TeX and a PDF viewer from the system (install.sh): texlive on
    # Fedora, BasicTeX + Skim on the Mac.
    plugins.vimtex = {
      enable = true;
      texlivePackage = null; # the system's TeX
      settings = {
        # latexmk is what makes this "hot reload": `-pvc` keeps watching the
        # sources, rebuilds on every write, and reruns LaTeX until references,
        # citations and the TOC settle.
        compiler_method = "latexmk";
        compiler_latexmk = {
          continuous = 1; # the `-pvc` watch loop
          aux_dir = ".aux"; # keep .aux/.fls/.fdb_latexmk clutter out of the way...
          out_dir = ""; # ...but leave the PDF next to the .tex
          options = [
            "-verbose"
            "-file-line-error" # error format VimTeX parses into the quickfix list
            "-synctex=1" # jumping between editor and PDF
            "-interaction=nonstopmode" # never block waiting for input on an error
          ];
        };

        # Open the viewer after the first successful compile. VimTeX hooks
        # `User VimtexEventCompileSuccess` for this, the only reliable way to
        # sequence "compile, then view": a cold first build can take many seconds.
        view_automatic = 1;

        # Build the quickfix list but never pop it open. Real diagnostics come
        # from texlab, inline like any other LSP; `<leader>q` for the full list.
        quickfix_mode = 0;
        # Hide the noisiest LaTeX warnings that are almost never actionable
        quickfix_ignore_filters = [
          "Underfull \\\\hbox"
          "Overfull \\\\hbox"
          "LaTeX Warning: .\\+ float specifier changed to"
          "Package hyperref Warning: Token not allowed in a PDF string"
        ];

        indent_enabled = 1;
        syntax_conceal_disable = 0; # conceal $\alpha$ as α etc.
      };
    };

    # ============================================================
    # LIVE SHARE: real-time collaborative editing (pair programming)
    # ============================================================
    # NOT Microsoft's Visual Studio Live Share: that protocol is closed and has
    # no Neovim client. This is an open protocol. A VS Code user joins with the
    # "Open Pair" extension (`ext install darkerthanblack2000.open-pair`), not
    # Microsoft's Live Share. Both directions work.
    #
    # Hosting: `<leader>cs` opens an SSH reverse tunnel and copies the share URL.
    # The other person joins with Open Pair, or `<leader>cj` / `:LiveShareJoin
    # <url>` in Neovim. You approve each guest. `<leader>cq` when done.
    #
    # Safety: anyone with the URL can ask to join; your approval is the only
    # gate. Don't paste it anywhere public, host from the project directory (not
    # $HOME, or the guest sees ~/.ssh), and stop when you're finished.
    #
    # Requires: ssh, openssl (libcrypto, for end-to-end encryption), and a
    # clipboard tool (wl-copy / pbcopy).
    plugins.live-share = {
      enable = true;
      settings = {
        # Shown to other participants next to your cursor
        username.__raw = "vim.env.USER or 'nvim'";
        # 'ws': WebSocket through a public relay, works behind NAT/firewalls.
        # ('punch' is direct UDP but needs the `punch` luarocks library.)
        transport = "ws";
        # The one relay that needs no account and no SSH key registration
        service = "nokey@localhost.run";
        port_internal = 9876; # only reached through the tunnel
        port = 80; # what localhost.run hands out
        max_attempts = 40; # ~250ms ticks to wait for the tunnel
        service_url = "/tmp/service.url";
        # Fallback when autodetecting libcrypto fails. A Nix-built nvim can't
        # load the system's (Nix's loader skips /usr/lib64, and Fedora's
        # libcrypto needs Fedora's libz), so use Nix's openssl.
        openssl_lib = "${pkgs.openssl.out}/lib/libcrypto${pkgs.stdenv.hostPlatform.extensions.sharedLibrary}";
        debug = false; # flip and check `:messages` if a session won't establish
      };
    };

    # ============================================================
    # LUA THAT NO NIXVIM OPTION COVERS
    # ============================================================

    # Must run before VimTeX loads
    extraConfigLuaPre = ''
      -- VimTeX's PDF viewer, chosen at startup from what this machine has. Runs
      -- before VimTeX loads, which reads these globals when it starts.
      --   zathura  -- best supported on Linux, reloads instantly, full SyncTeX
      --   okular   -- ships with KDE, auto-reloads, forward SyncTeX only
      --   xdg-open -- last resort: no SyncTeX, reload depends on the app
      -- On the Mac: Skim if it is installed (reloads, full SyncTeX), else `open`,
      -- which hands the PDF to the default app (usually Preview).
      if vim.fn.has 'mac' == 1 then
        if vim.fn.isdirectory '/Applications/Skim.app' == 1 or vim.fn.isdirectory(vim.fn.expand '~/Applications/Skim.app') == 1 then
          vim.g.vimtex_view_method = 'skim'
        else
          vim.g.vimtex_view_method = 'general'
          vim.g.vimtex_view_general_viewer = 'open'
          vim.g.vimtex_view_general_options = '@pdf'
        end
      elseif vim.fn.executable 'zathura' == 1 then
        vim.g.vimtex_view_method = 'zathura'
      elseif vim.fn.executable 'okular' == 1 then
        vim.g.vimtex_view_method = 'general'
        vim.g.vimtex_view_general_viewer = 'okular'
        vim.g.vimtex_view_general_options = '--noraise --unique file:@pdf\\#src:@line@tex'
      else
        vim.g.vimtex_view_method = 'general'
        vim.g.vimtex_view_general_viewer = 'xdg-open'
        vim.g.vimtex_view_general_options = '@pdf'
      end
    '';

    extraConfigLua = ''
      -- ------------------------------------------------------------
      -- cplings hard mode
      -- ------------------------------------------------------------
      -- "Hard mode" for cplings: inside ~/cplings there is no LSP, no autocompletion and
      -- no inline diagnostics, so you learn from the compiler output instead.
      -- Syntax highlighting (treesitter) stays on.
      --
      -- Escape hatch: start nvim with `CPLINGS_LSP=1 nvim ...` to get everything back.

      if vim.env.CPLINGS_LSP ~= '1' then
        local cplings_root = vim.fs.normalize '~/cplings'

        local function in_cplings(bufnr)
          local name = vim.api.nvim_buf_get_name(bufnr)
          if name == ''' then name = vim.fn.getcwd() end
          name = vim.fs.normalize(name)
          return name == cplings_root or vim.startswith(name, cplings_root .. '/')
        end

        local group = vim.api.nvim_create_augroup('cplings-hard-mode', { clear = true })

        -- Detach any language server (clangd) that tries to attach to a cplings buffer.
        vim.api.nvim_create_autocmd('LspAttach', {
          group = group,
          callback = function(ev)
            if not in_cplings(ev.buf) then return end
            vim.schedule(function()
              if vim.api.nvim_buf_is_valid(ev.buf) then vim.lsp.buf_detach_client(ev.buf, ev.data.client_id) end
              -- Shut the server down entirely once no buffers use it anymore.
              local client = vim.lsp.get_client_by_id(ev.data.client_id)
              if client and vim.tbl_isempty(client.attached_buffers) then client:stop() end
            end)
          end,
        })

        -- Turn off blink.cmp completion and diagnostics for cplings buffers.
        vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile', 'BufEnter' }, {
          group = group,
          callback = function(ev)
            if not in_cplings(ev.buf) then return end
            vim.b[ev.buf].completion = false -- blink.cmp's default `enabled` checks this
            vim.diagnostic.enable(false, { bufnr = ev.buf })
          end,
        })
      end

      -- ------------------------------------------------------------
      -- Markdown -> PDF live preview (pandoc + auto-reloading PDF viewer)
      -- ------------------------------------------------------------
      do
        -- ============================================================
        -- Markdown -> PDF live preview (pandoc + auto-reloading PDF viewer)
        -- ============================================================
        --
        -- Workflow:
        --   1. Open and save a .md file.
        --   2. `:MarkdownPdf` (or `<leader>mp`) -- renders it to a PDF next to the
        --      source and opens your PDF viewer.
        --   3. Every `:w` re-renders. The viewer notices the file changed and reloads,
        --      so the preview tracks what you type as fast as you save.
        --   4. `:MarkdownPdfStop` (or `<leader>ms`) stops watching.
        --
        -- Why not a browser-based previewer? You asked for a PDF, and pandoc's LaTeX
        -- output is the same pipeline that renders the .tex files above -- so a
        -- markdown doc and a LaTeX doc come out looking consistent.
        --
        -- Requires: pandoc + a LaTeX engine (xelatex) + a PDF viewer.
        -- Tunables (set in init.lua before this loads, or with :lua):
        --   vim.g.markdown_pdf_engine     -- default 'xelatex'
        --   vim.g.markdown_pdf_args       -- table of extra pandoc args, APPENDED to the
        --                                    defaults (a later -V of the same key wins)
        --   vim.g.markdown_pdf_viewer     -- default: first of zathura / okular / xdg-open
        --                                    (`open` on the Mac)
        --   vim.g.markdown_pdf_mainfont   -- body font, default 'Liberation Sans'
        --   vim.g.markdown_pdf_monofont   -- code font, default 'Adwaita Mono'
        --   vim.g.markdown_pdf_mono_scale -- code size vs body, default '0.85' (GitHub's ratio)
        --   vim.g.markdown_pdf_highlight  -- pandoc --highlight-style, default 'pygments'
        --   vim.g.markdown_pdf_mermaid    -- render ```mermaid fences, default true
        --   vim.g.markdown_pdf_mermaid_theme      -- default 'neutral'
        --   vim.g.markdown_pdf_mermaid_background -- default 'white'

        local M = {}

        --- Per-buffer preview state, keyed by bufnr.
        --- @type table<integer, { source: string, pdf: string, tmp: string, viewer: vim.SystemObj?, running: boolean, pending: boolean }>
        local sessions = {}

        local augroup = vim.api.nvim_create_augroup('custom-markdown-pdf', { clear = true })

        local function notify(msg, level) vim.notify('[markdown-pdf] ' .. msg, level or vim.log.levels.INFO) end

        --- Pick a PDF viewer that reloads when the file on disk changes.
        --- zathura and okular both watch the file; xdg-open delegates to whatever is
        --- registered for application/pdf and may not reload. On the Mac, `open` hands
        --- the PDF to the default app: Preview reloads it when you switch back to it,
        --- Skim when its "check for file changes" setting is on.
        local function find_viewer()
          if vim.g.markdown_pdf_viewer then return vim.g.markdown_pdf_viewer end
          if vim.fn.has 'mac' == 1 then return 'open' end
          for _, candidate in ipairs { 'zathura', 'okular' } do
            if vim.fn.executable(candidate) == 1 then return candidate end
          end
          return 'xdg-open'
        end

        -- Approximate how GitHub renders a README in light mode: system sans for prose,
        -- a smaller mono for code, blue links, on white.
        --
        -- The font choices are constrained by what XeTeX can actually embed on this box:
        --   * Adwaita Sans (Fedora's UI font) ships only as a VARIABLE font -- xdvipdfmx
        --     rejects it outright with "Invalid font: -1".
        --   * Cantarell ships no italic, so markdown emphasis would silently degrade.
        --   * Liberation Sans has the full regular/italic/bold/bold-italic set, covers
        --     arrows, and is Arial-metric -- which is in GitHub's own CSS font stack.
        local DEFAULT_MAINFONT = 'Liberation Sans'
        -- Adwaita Mono is the only fixed-width font installed here that covers arrows
        -- such as U+21C4; Liberation Mono, Noto Sans Mono and JetBrains Mono Nerd all
        -- drop them without failing the build, leaving a blank gap in the PDF.
        local DEFAULT_MONOFONT = 'Adwaita Mono'
        local LINK_COLOR = '[HTML]{0969DA}' -- GitHub's light-theme link blue

        -- ```mermaid fences are turned into vector PDFs by pandoc/mermaid.lua, which
        -- shells out to mermaid-cli (mmdc). Both pieces are optional: if either is
        -- missing we just don't add the filter, and the fence degrades to a verbatim
        -- code block -- exactly what pandoc does unaided. So a machine without mmdc
        -- still renders every document, it just shows the diagram as source.
        local MERMAID_FILTER = vim.fs.joinpath(vim.fn.stdpath 'config', 'pandoc', 'mermaid.lua')

        local function mermaid_enabled()
          if vim.g.markdown_pdf_mermaid == false then return false end
          return vim.fn.executable 'mmdc' == 1 and vim.fn.filereadable(MERMAID_FILTER) == 1
        end

        --- Passed through to the filter. Merged with the parent environment, not
        --- replacing it -- mmdc needs PATH and HOME to find Chromium.
        local function mermaid_env()
          if not mermaid_enabled() then return nil end
          return {
            MERMAID_THEME = vim.g.markdown_pdf_mermaid_theme or 'neutral',
            MERMAID_BACKGROUND = vim.g.markdown_pdf_mermaid_background or 'white',
          }
        end

        local function pandoc_args(source, target)
          local args = {
            'pandoc',
            source,
            '-o',
            target,
            '--standalone',
            '--pdf-engine=' .. (vim.g.markdown_pdf_engine or 'xelatex'),
            '--from=markdown+yaml_metadata_block+tex_math_dollars+pipe_tables+task_lists',
            '--highlight-style=' .. (vim.g.markdown_pdf_highlight or 'pygments'),
            '--toc-depth=3',
            '-V',
            'geometry:margin=1in',
            '-V',
            'mainfont=' .. (vim.g.markdown_pdf_mainfont or DEFAULT_MAINFONT),
            '-V',
            'monofont=' .. (vim.g.markdown_pdf_monofont or DEFAULT_MONOFONT),
            '-V',
            'monofontoptions=Scale=' .. (vim.g.markdown_pdf_mono_scale or '0.85'),
            '-V',
            'colorlinks=true',
            '-V',
            'linkcolor=' .. LINK_COLOR,
            '-V',
            'urlcolor=' .. LINK_COLOR,
            '-V',
            'toccolor=' .. LINK_COLOR,
          }
          if mermaid_enabled() then
            vim.list_extend(args, {
              '--lua-filter=' .. MERMAID_FILTER,
              -- adjustbox's `max width` key caps a wide diagram at the text block
              -- without upscaling a small one, which width=\linewidth would do.
              '-V',
              'header-includes=\\usepackage[export]{adjustbox}',
            })
          end

          -- Appended rather than substituted: overriding one setting shouldn't silently
          -- drop the fonts and margins with it. pandoc lets a later -V win.
          vim.list_extend(args, vim.g.markdown_pdf_args or {})
          return args
        end

        --- Render `session.source` to a temp file, then atomically move it into place.
        --- Rendering straight to the final path would let the viewer pick up a
        --- half-written PDF and flash an error; rename(2) on the same filesystem is atomic.
        local function render(bufnr, on_first_success)
          local session = sessions[bufnr]
          if not session then return end

          if session.running then
            session.pending = true -- coalesce writes that land mid-build
            return
          end
          session.running = true

          vim.system(pandoc_args(session.source, session.tmp), { text = true, cwd = vim.fs.dirname(session.source), env = mermaid_env() }, function(result)
            vim.schedule(function()
              session.running = false

              if result.code ~= 0 then
                vim.fn.delete(session.tmp)
                local err = vim.trim((result.stderr or ''') ~= ''' and result.stderr or (result.stdout or 'pandoc failed'))
                notify('render failed:\n' .. err, vim.log.levels.ERROR)
                return
              end

              -- The mermaid filter degrades a broken diagram to a code block instead of
              -- failing the build, so pandoc exits 0 and this is the only sign of it.
              local stderr = result.stderr or '''
              if stderr:find '%[mermaid%.lua%]' then notify('mermaid: ' .. vim.trim(stderr), vim.log.levels.WARN) end

              local ok, rename_err = vim.uv.fs_rename(session.tmp, session.pdf)
              if not ok then
                notify('could not replace ' .. session.pdf .. ': ' .. tostring(rename_err), vim.log.levels.ERROR)
                return
              end

              if on_first_success then on_first_success() end

              if session.pending then
                session.pending = false
                render(bufnr) -- a save arrived while we were building; rebuild once
              end
            end)
          end)
        end

        local function open_viewer(bufnr)
          local session = sessions[bufnr]
          if not session or session.viewer then return end

          local viewer = find_viewer()
          session.viewer = vim.system({ viewer, session.pdf }, { detach = true }, function()
            vim.schedule(function()
              if sessions[bufnr] then sessions[bufnr].viewer = nil end
            end)
          end)
          notify('previewing in ' .. viewer .. ': ' .. vim.fn.fnamemodify(session.pdf, ':~'))
        end

        function M.start(bufnr)
          bufnr = bufnr or vim.api.nvim_get_current_buf()

          local source = vim.api.nvim_buf_get_name(bufnr)
          if source == ''' then return notify('save the buffer to a file first', vim.log.levels.WARN) end
          if vim.fn.executable 'pandoc' == 0 then return notify('pandoc is not installed (it comes from home-manager, home/shared/nvim.nix)', vim.log.levels.ERROR) end

          if sessions[bufnr] then
            render(bufnr, function() open_viewer(bufnr) end) -- already watching: just refresh
            return
          end

          local dir, name = vim.fs.dirname(source), vim.fn.fnamemodify(source, ':t:r')
          sessions[bufnr] = {
            source = source,
            pdf = vim.fs.joinpath(dir, name .. '.pdf'),
            -- Hidden, and still ends in .pdf so pandoc can infer the output format.
            tmp = vim.fs.joinpath(dir, '.' .. name .. '.md-preview.pdf'),
            running = false,
            pending = false,
          }

          vim.api.nvim_create_autocmd('BufWritePost', {
            group = augroup,
            buffer = bufnr,
            desc = 'Re-render the markdown PDF preview',
            callback = function() render(bufnr) end,
          })

          -- Writing the buffer is what the viewer reacts to, so a preview of an
          -- unsaved buffer would immediately look stale. Flush it first.
          if vim.bo[bufnr].modified then vim.cmd 'silent write' end

          notify 'rendering...'
          render(bufnr, function() open_viewer(bufnr) end)
        end

        function M.stop(bufnr)
          bufnr = bufnr or vim.api.nvim_get_current_buf()
          local session = sessions[bufnr]
          if not session then return notify 'no preview running for this buffer' end

          vim.api.nvim_clear_autocmds { group = augroup, buffer = bufnr }
          vim.fn.delete(session.tmp)
          -- The viewer window is left open on purpose: the PDF is a real artifact you
          -- may still want to read or send to someone.
          sessions[bufnr] = nil
          notify 'preview stopped (PDF kept)'
        end

        vim.api.nvim_create_user_command('MarkdownPdf', function() M.start() end, { desc = 'Live-preview this markdown buffer as a PDF' })
        vim.api.nvim_create_user_command('MarkdownPdfStop', function() M.stop() end, { desc = 'Stop the markdown PDF live preview' })

        vim.api.nvim_create_autocmd('FileType', {
          pattern = { 'markdown', 'markdown.mdx' },
          group = augroup,
          callback = function(event)
            -- Prose settings, matching the LaTeX ones.
            vim.opt_local.wrap = true
            vim.opt_local.linebreak = true
            vim.opt_local.spell = true
            vim.keymap.set({ 'n', 'x' }, 'j', "v:count == 0 ? 'gj' : 'j'", { buffer = event.buf, expr = true })
            vim.keymap.set({ 'n', 'x' }, 'k', "v:count == 0 ? 'gk' : 'k'", { buffer = event.buf, expr = true })

            vim.keymap.set('n', '<leader>mp', function() M.start(event.buf) end, { buffer = event.buf, desc = '[M]arkdown: start PDF [P]review' })
            vim.keymap.set('n', '<leader>ms', function() M.stop(event.buf) end, { buffer = event.buf, desc = '[M]arkdown: [S]top PDF preview' })

            pcall(function() require('which-key').add { { '<leader>m', group = '[M]arkdown', buffer = event.buf } } end)
          end,
        })

        -- Don't leave orphaned state (or a stray temp file) when the buffer goes away.
        vim.api.nvim_create_autocmd({ 'BufDelete', 'VimLeavePre' }, {
          group = augroup,
          callback = function(event)
            local session = sessions[event.buf]
            if session then
              vim.fn.delete(session.tmp)
              sessions[event.buf] = nil
            end
          end,
        })
      end
    '';

    # The pandoc filter markdown-pdf uses to render ```mermaid fences, and the
    # configs it hands to mermaid-cli. Written to ~/.config/nvim/pandoc/.
    extraFiles."pandoc/mermaid.lua".text = ''
      --[[
        Pandoc Lua filter: render ```mermaid fences to vector PDF via mermaid-cli.

        Why a filter and not `mermaid-filter` from npm:
          * mermaid-filter shells out to a fresh headless Chromium for EVERY diagram on
            EVERY run. With a preview that re-renders on each :w that is 2-5s of lag per
            save. This filter content-hashes each diagram and only re-renders the ones
            that actually changed, so an unchanged doc costs zero Chromium launches.
          * It writes its temp files into the current directory; this one keeps them in
            the XDG cache.

        Failure behaviour is deliberate: if mmdc is missing or errors, the original code
        block is left untouched and a warning goes to stderr. A broken diagram degrades
        to visible source text -- it never fails the whole PDF build.

        Env vars (set by the markdown-pdf plugin, all optional):
          MERMAID_MMDC        path to mmdc            (default: 'mmdc' on PATH)
          MERMAID_THEME       mermaid theme           (default: 'neutral')
          MERMAID_BACKGROUND  diagram background      (default: 'white')
          MERMAID_CACHE       cache directory         (default: $XDG_CACHE_HOME/...)
      --]]

      -- Bump to invalidate every cached diagram after changing render settings below.
      local CACHE_VERSION = '1'

      local function env(name, fallback)
        local v = os.getenv(name)
        if v == nil or v == ''' then return fallback end
        return v
      end

      local HOME = env('HOME', ''')
      local CONFIG_DIR = HOME .. '/.config/nvim/pandoc'

      local MMDC = env('MERMAID_MMDC', 'mmdc')
      local THEME = env('MERMAID_THEME', 'neutral')
      local BACKGROUND = env('MERMAID_BACKGROUND', 'white')
      local CACHE = env('MERMAID_CACHE', env('XDG_CACHE_HOME', HOME .. '/.cache') .. '/nvim-markdown-pdf/mermaid')

      local MERMAID_CONFIG = CONFIG_DIR .. '/mermaid-config.json'
      local PUPPETEER_CONFIG = CONFIG_DIR .. '/mermaid-puppeteer.json'

      local function exists(path)
        local fh = io.open(path, 'r')
        if fh then fh:close() return true end
        return false
      end

      local warned = false
      local function warn(msg)
        io.stderr:write('[mermaid.lua] ' .. msg .. '\n')
      end

      --- Render `code` to `out` (a .pdf path). Returns true on success.
      local function render(code, out)
        local mmd = out:gsub('%.pdf$', '.mmd')
        local fh, err = io.open(mmd, 'w')
        if not fh then
          warn('cannot write ' .. mmd .. ': ' .. tostring(err))
          return false
        end
        fh:write(code, '\n')
        fh:close()

        local args = {
          '--input', mmd,
          '--output', out,
          '--theme', THEME,
          '--backgroundColor', BACKGROUND,
          -- Crop the PDF page to the drawing instead of emitting a full A4 sheet with
          -- the diagram marooned in the top-left corner.
          '--pdfFit',
          '--quiet',
        }
        if exists(MERMAID_CONFIG) then
          table.insert(args, '--configFile')
          table.insert(args, MERMAID_CONFIG)
        end
        if exists(PUPPETEER_CONFIG) then
          table.insert(args, '--puppeteerConfigFile')
          table.insert(args, PUPPETEER_CONFIG)
        end

        -- pandoc.pipe execs directly (no shell), so nothing here needs quoting.
        local ok, perr = pcall(pandoc.pipe, MMDC, args, ''')
        if not ok then
          warn('mmdc failed: ' .. tostring(perr))
          os.remove(mmd)
          return false
        end
        if not exists(out) then
          warn('mmdc reported success but produced no file: ' .. out)
          return false
        end
        os.remove(mmd)
        return true
      end

      function CodeBlock(block)
        if not block.classes:includes('mermaid') then return nil end

        if not warned and not exists(CACHE) then
          pandoc.system.make_directory(CACHE, true)
        end

        local key = pandoc.utils.sha1(table.concat({ CACHE_VERSION, THEME, BACKGROUND, block.text }, '\0'))
        local out = CACHE .. '/' .. key .. '.pdf'

        if not exists(out) then
          if not render(block.text, out) then
            warned = true
            return nil -- leave the fence as literal text; the document still builds
          end
        end

        local caption = block.attributes['caption']

        if FORMAT:match('latex') then
          -- adjustbox's `max size` caps BOTH dimensions without upscaling a small
          -- diagram. Width alone is not enough: a tall graph scaled to \linewidth
          -- can exceed \textheight and overflow the page bottom.
          local tex = '\\begin{center}\n\\includegraphics[max size={\\linewidth}{0.75\\textheight}]{'
            .. out .. '}\n\\end{center}'
          if caption then
            return pandoc.Div({
              pandoc.RawBlock('latex', tex),
              pandoc.Para(pandoc.Emph(pandoc.Str(caption))),
            })
          end
          return pandoc.RawBlock('latex', tex)
        end

        local img = pandoc.Image(caption and pandoc.Str(caption) or {}, out)
        return pandoc.Para({ img })
      end
    '';
    extraFiles."pandoc/mermaid-config.json".text = builtins.toJSON {
      fontFamily = "Liberation Sans, Arial, Helvetica, sans-serif";
      themeVariables = {
        fontSize = "15px";
        primaryColor = "#f6f8fa";
        primaryBorderColor = "#57606a";
        primaryTextColor = "#1f2328";
        lineColor = "#57606a";
        clusterBkg = "#ffffff";
        clusterBorder = "#d0d7de";
      };
      flowchart = {
        useMaxWidth = false;
        htmlLabels = true;
        curve = "basis";
      };
      sequence.useMaxWidth = false;
      er.useMaxWidth = false;
      gantt.useMaxWidth = false;
    };
    extraFiles."pandoc/mermaid-puppeteer.json".text = builtins.toJSON {
      args = [
        "--no-sandbox"
        "--disable-gpu"
        "--disable-dev-shm-usage"
      ];
    };

    # Tools the plugins above shell out to
    extraPackages = [
      pkgs.prettierd
      pkgs.prettier    # conform's fallback when prettierd can't start
      pkgs.tree-sitter # the CLI nvim-treesitter builds parsers with (:TSInstall)
    ];
  };
}
