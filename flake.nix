{
  description = "Dotfiles: one home-manager config for Linux and macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, home-manager, ... }:
    let
      # Whoever runs `rebuild`, so the same config works for any username.
      # Needs --impure (rebuild passes it); under sudo, the user who ran sudo.
      user =
        let
          sudoUser = builtins.getEnv "SUDO_USER";
          envUser = builtins.getEnv "USER";
        in
        if sudoUser != "" then sudoUser
        else if envUser != "" && envUser != "root" then envUser
        else "yannf";   # pure evaluation, e.g. nix flake check

      # Standalone home-manager on a non-NixOS Linux, with or without the
      # sway desktop
      linux = system: desktop: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${system};
        extraSpecialArgs = { inherit user; };
        modules = [
          self.homeModules.default
          ./hosts/linux.nix
        ] ++ nixpkgs.lib.optional desktop self.homeModules.linux;
      };
    in
    {
      # Every machine: shell, editor, terminal, tmux, git
      homeModules.default = ./home/shared;

      # Linux desktop: sway, waybar, mako, fuzzel
      homeModules.linux = ./home/linux;

      # One keybinding table for sway and AeroSpace
      lib.keys = import ./home/keys.nix;

      # install.sh picks one; rebuild remembers it
      homeConfigurations = {
        "x86_64-linux" = linux "x86_64-linux" false;
        "x86_64-linux-desktop" = linux "x86_64-linux" true;
        "aarch64-linux" = linux "aarch64-linux" false;
        "aarch64-linux-desktop" = linux "aarch64-linux" true;
      };
    };
}
