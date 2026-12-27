final: prev: {
  spiced = prev.callPackage ./spiced/package.nix {
    rustPlatform = final.rustPlatformLatest;
  };
}
