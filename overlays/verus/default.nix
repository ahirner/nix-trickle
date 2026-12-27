{
  pkgs,
  rustToolchain,
}: let
  inherit (pkgs) lib stdenv;
  release = (lib.importJSON ../../releases/releases.json).verus;
  source = builtins.fetchTree release.source;
  requiredRust = (lib.importTOML "${source}/rust-toolchain.toml").toolchain.channel;
  loader =
    if stdenv.hostPlatform.isDarwin
    then "DYLD_LIBRARY_PATH"
    else "LD_LIBRARY_PATH";
in
  if rustToolchain.version != requiredRust
  then throw "Verus ${release.version} requires Rust ${requiredRust}, but the supplied toolchain is ${rustToolchain.version}."
  else
    import ../../releases pkgs {
      pname = "verus";
      nativeBuildInputs = [pkgs.unzip pkgs.makeWrapper pkgs.mdbook];
      buildInputs = [rustToolchain];

      installPhase = ''
        mkdir -p "$out/bin" "$out/libexec"
        cp rust_verify z3 lib*.rlib lib*${stdenv.hostPlatform.extensions.sharedLibrary} vstd.vir version.json "$out/libexec"
        chmod +x "$out/libexec/"{rust_verify,z3}
        makeWrapper "$out/libexec/rust_verify" "$out/bin/rust_verify" \
          --set VERUS_Z3_PATH "$out/libexec/z3" \
          --set ${loader} "${rustToolchain}/lib" \
          --add-flags "--sysroot ${rustToolchain}"

        docs="$out/share/doc/verus"
        mkdir -p "$docs"
        cp -R ${source}/{LICENSE,source/vstd} "$docs"
        for book in guide state_machines; do
          chapters=${source}/source/docs/$book/src
          printf '[book]\nsrc = "%s"\n[output.markdown]\n' "$chapters" > book.toml
          mdbook build -d "$docs/$book"
          cp -R "$chapters"/{SUMMARY.md,graphics} "$docs/$book"
        done
      '';

      postInstallCheck = ''
        grep -F '${release.source.rev}' "$out/libexec/version.json"
        echo 'use vstd::prelude::*; verus! { proof fn increment(x: int) { assert(x + 1 > x); } }' > proof.rs
        "$out/bin/rust_verify" --crate-type=lib proof.rs
      '';

      meta = {
        description = "Verus Rust verifier with Z3 and offline documentation";
        homepage = "https://github.com/verus-lang/verus";
        mainProgram = "rust_verify";
      };
    }
