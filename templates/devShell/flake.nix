{
  inputs = {
    nix-trickle.url = "github:ahirner/nix-trickle";
    # Last release with x86_64-darwin (binaries built until end of 2026), for Wine via Rosetta.
    nixpkgs-x86_64-darwin.url = "github:NixOS/nixpkgs/nixos-26.05";
    helix = {
      url = "github:helix-editor/helix";
      inputs.nixpkgs.follows = "nix-trickle/nixpkgs";
      inputs.rust-overlay.follows = "nix-trickle/rust-overlay";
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
          helix = helix.packages.${system}.default.override {
            # Helix pins a perl grammar whose bsearch clashes with glibc 2.44 (helix#16347).
            grammarOverlays = [
              (_: _: {
                perl = tree-sitter.buildGrammar {
                  language = "perl";
                  version = "2.0.0aa5600c";
                  src = fetchFromGitHub {
                    owner = "tree-sitter-perl";
                    repo = "tree-sitter-perl";
                    rev = "aa5600c8df1eb9ed111db72e20c741dd73ec336a";
                    hash = "sha256-APt/3LOHO6LgzQGugS3fY6d55hyVb6nbOhIEu5Atn4c=";
                  };
                };
              })
            ];
          };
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
