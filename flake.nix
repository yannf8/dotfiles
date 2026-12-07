{
  description = "Yann's dotfiles: home-manager for Linux and macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, home-manager, ... }: {
    # Every machine, Linux or macOS: shell, editor, terminal, tmux, git
    homeModules.default = ./home/shared;

    # Linux desktop: sway, waybar, mako, fuzzel
    homeModules.linux = ./home/linux;

    # One keybinding table, turned into sway bindings here and AeroSpace
    # bindings in dotfiles-macos
    lib.keys = import ./home/keys.nix;

    # This laptop (Fedora). `home-manager switch --flake ~/dotfiles` picks it
    # by username.
    homeConfigurations.yannf = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        self.homeModules.default
        self.homeModules.linux
        ./hosts/fedora.nix
      ];
    };
  };
}
