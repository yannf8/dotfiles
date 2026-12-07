# bash is not the login shell anywhere, but scripts and `bash -l` still read
# these files. The system bash is used (dnf / macOS).
{ lib, pkgs, ... }:
let
  # QSYS_ROOTDIR: Quartus, installed on the Fedora laptop only
  env = ''
    [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
  '' + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
    export QSYS_ROOTDIR="$HOME/intelFPGA_lite/18.1/quartus/sopc_builder/bin"
  '';
in
{
  programs.bash = {
    enable = true;
    package = null;

    # home-manager's defaults (bash-completion from Nix, HISTSIZE=10000,
    # histappend/extglob/globstar/checkjobs) would change what Fedora's
    # /etc/bashrc already sets up, so leave all of that to the system.
    enableCompletion = false;
    historySize = null;
    historyFileSize = null;
    shellOptions = [ ];

    # Read by login shells (bash -l, sh) before .bashrc
    profileExtra = env;

    # Runs for every bash, interactive or not, like the old .bashrc
    bashrcExtra = lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      # Fedora's global definitions (prompt, completion, aliases)
      if [ -f /etc/bashrc ]; then
          . /etc/bashrc
      fi
    '' + ''
      if ! [[ "$PATH" =~ "$HOME/.local/bin:$HOME/bin:" ]]; then
          PATH="$HOME/.local/bin:$HOME/bin:$PATH"
      fi
      export PATH

      # Machine-local scripts, not tracked
      if [ -d ~/.bashrc.d ]; then
          for rc in ~/.bashrc.d/*; do
              if [ -f "$rc" ]; then
                  . "$rc"
              fi
          done
      fi
      unset rc
    '' + env;
  };
}
