{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    hypr-voice-control = {
      url = "github:kugelest/hypr-voice-control";
      flake = false;
    };
  };

  outputs = inputs @ {
    self,
    nixpkgs,
    home-manager,
    ...
  }: let
    mkHost = {
      system,
      hostDir,
      username ? "stefan",
    }:
      nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {inherit inputs;};
        modules = [
          (hostDir + "/configuration.nix")
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {inherit inputs;};
            home-manager.users.${username} = hostDir + "/home.nix";
          }
        ];
      };

    quickshell-desktop = nixpkgs.legacyPackages.x86_64-linux.callPackage ./packages/quickshell-desktop {};
  in {
    packages.x86_64-linux.quickshell-desktop = quickshell-desktop;

    checks.x86_64-linux.quickshell-desktop = self.packages.x86_64-linux.quickshell-desktop;

    nixosConfigurations = {
      nixos = mkHost {
        system = "x86_64-linux";
        hostDir = ./hosts/nixos;
      };

      hp-laptop = mkHost {
        system = "x86_64-linux";
        hostDir = ./hosts/hp-laptop;
      };

      server = mkHost {
        system = "aarch64-linux";
        hostDir = ./hosts/server;
      };
    };
  };
}
