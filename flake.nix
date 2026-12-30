{
  description = "PitchNet — open-source vocal and polyphonic pitch editor with neural resynthesis";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          pitchnet = pkgs.callPackage ./nix/package.nix { };
        in
        {
          default = pitchnet;
          inherit pitchnet;
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          pitchnet-rocm = pkgs.callPackage ./nix/package.nix { rocmSupport = true; };
          pitchnet-cuda = pkgs.callPackage ./nix/package.nix { cudaSupport = true; };
        }
      );

      overlays.default = final: _prev: {
        pitchnet = final.callPackage ./nix/package.nix { };
        pitchnet-rocm = final.callPackage ./nix/package.nix { rocmSupport = true; };
      };

      nixosModules.default = import ./nix/nixos-module.nix self;
      homeManagerModules.default = import ./nix/home-manager-module.nix self;
    };
}
