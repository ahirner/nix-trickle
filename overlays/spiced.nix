final: prev: {
  # Override the toolchain with e.g. rust-overlay:
  #   spiced.override {rustPlatform = makeRustPlatform {cargo = toolchain; rustc = toolchain;};}
  spiced = prev.callPackage ./spiced/package.nix {
    inherit (prev.rustPackages_1_100) rustPlatform;
  };
}
