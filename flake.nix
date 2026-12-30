{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    inputs@{ nixpkgs, home-manager, ... }:
    let
      mkHost =
        {
          system,
          hostDir,
          username ? "stefan",
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            (hostDir + "/configuration.nix")
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit inputs; };
              home-manager.users.${username} = hostDir + "/home.nix";
            }
          ];
        };
    in
    {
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
