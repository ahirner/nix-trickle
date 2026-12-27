final: prev: {
  korsai = import ../releases prev {
    pname = "korsai";
    buildInputs = prev.lib.optional prev.stdenv.hostPlatform.isLinux prev.zlib;

    installPhase = ''
      mkdir -p "$out/bin" "$out/libexec/korsai"
      cp -R bin lib "$out/libexec/korsai"
      ln -s "$out/libexec/korsai/bin/"{korsai,cargo-korsai} "$out/bin"
      install -Dm644 -t "$out/share/doc/korsai" LICENSE THIRD_PARTY_LICENSES
    '';

    postInstallCheck = ''
      export HOME="$TMPDIR"
      "$out/libexec/korsai/bin/cargo" new --vcs none demo
      "$out/bin/korsai" check demo
    '';

    meta = {
      description = "Compiler-backed Rust workspace linter";
      homepage = "https://github.com/PfauLabs/korsai";
    };
  };
}
