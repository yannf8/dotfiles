{
  description = "Dotfiles: one home-manager config for Linux and macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    # Neovim configured in Nix (home/shared/nvim.nix). No nixpkgs.follows:
    # nixvim builds Neovim and its plugins from the nixpkgs it was tested
    # against (it warns if you override it).
    nixvim.url = "github:nix-community/nixvim";

    # The fake mission-control dashboard (its own flake)
    metric-x.url = "github:yannf8/metric-x";
    metric-x.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, home-manager, nix-darwin, nixvim, metric-x, ... }:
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
      # sway desktop, plus a machine's own module if it has one
      linux = system: desktop: machine: home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${system};
        extraSpecialArgs = { inherit user; };
        modules = [
          self.homeModules.default
          ./hosts/linux.nix
        ] ++ nixpkgs.lib.optional desktop self.homeModules.linux
          ++ nixpkgs.lib.optional (machine != null) machine;
      };
    in
    {
      # Every machine: shell, editor, terminal, tmux, git
      homeModules.default = {
        imports = [ ./home/shared nixvim.homeModules.nixvim ];
      };

      # Linux desktop: sway, waybar, mako, fuzzel
      homeModules.linux = ./home/linux;

      # macOS: Homebrew and OrbStack in the shell, Mac-only commands
      homeModules.darwin = ./home/darwin;

      # One keybinding table for sway and AeroSpace
      lib.keys = import ./home/keys.nix;

      # install.sh picks one; rebuild remembers it
      homeConfigurations = {
        "x86_64-linux" = linux "x86_64-linux" false null;
        "x86_64-linux-desktop" = linux "x86_64-linux" true null;
        "aarch64-linux" = linux "aarch64-linux" false null;
        "aarch64-linux-desktop" = linux "aarch64-linux" true null;

        # Machines with keys or hardware of their own (install.sh spots them)
        "macbook-air-m1" = linux "aarch64-linux" true ./hosts/macbook-air-m1.nix;
      };

      # Apple Silicon Mac: nix-darwin for the system, home-manager inside it
      darwinConfigurations.mac = nix-darwin.lib.darwinSystem {
        specialArgs = { inherit user; };
        modules = [
          ./hosts/mac
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            # Existing files home-manager takes over are renamed, not overwritten
            home-manager.backupFileExtension = "before-home-manager";
            home-manager.extraSpecialArgs = { inherit user; };
            nixpkgs.overlays = [ metric-x.overlays.default ];
            home-manager.users.${user}.imports = [
              self.homeModules.default
              self.homeModules.darwin
            ];
          }
        ];
      };
    };
}
