final: prev: {
  tsuka = import ../releases prev {
    pname = "tsuka";
    sourceRoot = ".";

    installPhase = ''
      install -Dm755 tsuka "$out/bin/tsuka"
    '';

    meta = {
      description = "Whole-program TypeScript linter";
      homepage = "https://github.com/PfauLabs/tsuka";
    };
  };
}
