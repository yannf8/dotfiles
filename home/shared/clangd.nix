# clangd itself stays the distro's (Fedora) or Xcode's: nvim's LSP setup
# (nvim.nix) uses that one. This only sets the C++ standard for loose files that have
# no compile_commands.json.
{
  home.file.".clangd".text = ''
    CompileFlags:
      Add:
        - -std=c++23
  '';
}
