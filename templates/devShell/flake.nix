{
  inputs = {
    nix-trickle.url = "github:ahirner/nix-trickle";
    # Last release with x86_64-darwin (binaries built until end of 2026), for Wine via Rosetta.
    nixpkgs-x86_64-darwin.url = "github:NixOS/nixpkgs/nixos-26.05";
    helix = {
      url = "github:helix-editor/helix";
      inputs.nixpkgs.follows = "nix-trickle/nixpkgs";
    };
  };
  outputs = {
    nix-trickle,
    nixpkgs-x86_64-darwin,
    helix,
    ...
  }:
    nix-trickle.lib.eachSystem' ({
      pkgs,
      system,
    }: let
      checks = with pkgs;
        {
          inherit micromamba grafana;
          helix = helix.packages.${system}.default;
        }
        // lib.optionalAttrs (stdenv.hostPlatform.system == "x86_64-linux") {
          wine = wineWow64Packages.staging;
        }
        // lib.optionalAttrs (stdenv.hostPlatform.system == "aarch64-darwin") {
          wine = nixpkgs-x86_64-darwin.legacyPackages.${system}.pkgsx86_64Darwin.wineWow64Packages.staging;
        };
    in {
      inherit checks;
      devShells.default = pkgs.mkShell {
        packages = builtins.attrValues checks;
      };
    });
}
