{
  inputs.herdr.url = "github:herdrdev/herdr";
  inputs.herdr.inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.url = "github:nix-community/home-manager";
  inputs.home-manager.inputs.nixpkgs.follows = "nixpkgs";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

  outputs = inputs: let
    inherit (inputs.nixpkgs) lib;

    system = "aarch64-darwin";
    pkgs = inputs.nixpkgs.legacyPackages.${system};

    moduleEntries = lib.filterAttrs (
      name: type: type == "directory" || lib.hasSuffix ".nix" name
    ) (builtins.readDir ./modules);
    modules =
      lib.mapAttrsToList (name: _: ./modules/${name}) moduleEntries
      ++ [{nixpkgs.overlays = [inputs.herdr.overlays.default];}];

    homeConfiguration = inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs modules;
      extraSpecialArgs = {
        colors = import ./colors.nix;
        identity = import ./identity.nix;
      };
    };
    inherit (homeConfiguration) activationPackage;
  in {
    checks.${system} = {
      home = activationPackage;
    };
    home = activationPackage;
    homeConfigurations.maas = homeConfiguration;
  };
}
