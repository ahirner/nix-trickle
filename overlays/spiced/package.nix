{
  lib,
  stdenv,
  callPackage,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  cmake,
  protobuf,
  installShellFiles,
  clang,
  lld,
  openssl,
  aws-lc,
  libgit2,
  libssh2,
  oniguruma,
  zlib,
  zstd,
  apple-sdk,
  versionCheckHook,
  mkShell,
}: let
  inherit (rustPlatform.rust) cargo rustc;
  isAarch64Linux = stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isAarch64;
  pdfium = callPackage ./pdfium.nix {};
  nativeBuildInputs =
    [pkg-config cmake protobuf installShellFiles rustPlatform.bindgenHook]
    ++ lib.optionals isAarch64Linux [clang lld];
  # TLS/crypto from the system: rustls via aws-lc, OpenSSL, and libgit2/libssh2.
  buildInputs =
    [openssl.dev aws-lc libgit2 libssh2 oniguruma zlib zstd]
    ++ lib.optionals stdenv.hostPlatform.isDarwin [apple-sdk];
  # ld64 inserts ARM64 branch islands in __text, not ctor's __text_startup.
  linkerSetup = lib.optionalString stdenv.hostPlatform.isDarwin ''
    export NIX_LDFLAGS="''${NIX_LDFLAGS-} -rename_section __TEXT __text_startup __TEXT __text"
  '';
  # Spice's SQLite fork compiles the decimal extension into its bundled build.
  bundledSqlite = ''
    unset LIBSQLITE3_SYS_USE_PKG_CONFIG
  '';
  env = {
    OPENSSL_NO_VENDOR = 1;
    AWS_LC_SYS_USE_SYSTEM = 1;
    LIBGIT2_NO_VENDOR = 1;
    LIBSSH2_SYS_USE_PKG_CONFIG = 1;
    PDFIUM_LIB_PATH = "${pdfium}/lib";
    PDFIUM_INCLUDE_PATH = "${pdfium}/include";
  };
in
  rustPlatform.buildRustPackage rec {
    pname = "spiced";
    version = "2.4.2";

    src = fetchFromGitHub {
      owner = "spiceai";
      repo = "spiceai";
      tag = "v${version}";
      hash = "sha256-hCL7atdTU1M45A2kiaimpSOV8FTL/9iQDTdiSe29r00=";
    };
    cargoDeps =
      (rustPlatform.fetchCargoVendor {
        inherit pname version src;
        hash = "sha256-t/hw3yJ6ZOS93Y0C7FpbuW5w+SeU2bVkLguxQJIegXM=";
      }).overrideAttrs (old: {
        # Git vendoring omits Vortex's workspace README.
        buildCommand =
          old.buildCommand
          + ''
            for vortex_library in "$out"/source-git-*/vortex-[0-9]*/src/lib.rs; do
              chmod u+w "$vortex_library" "$(dirname "$vortex_library")"
              sed -i '/^#!\[doc = include_str!/d' "$vortex_library"
            done
          '';
      });

    inherit nativeBuildInputs buildInputs env;
    preBuild = linkerSetup + bundledSqlite;
    cargoBuildFlags = ["--package=spiced"];
    buildNoDefaultFeatures = true;
    buildFeatures = ["flightsql" "postgres" "sqlite" "vortex" "release"];

    doCheck = false;
    nativeInstallCheckInputs = [versionCheckHook];
    doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    versionCheckProgramArg = "--version";

    passthru.patchedCargoDeps = cargoDeps;
    passthru.pdfium = pdfium;
    passthru.devShell = mkShell {
      packages = [cargo rustc] ++ nativeBuildInputs;
      inherit buildInputs env;
      shellHook = linkerSetup;
    };

    meta = {
      description = "CDN for databases";
      homepage = "https://docs.spiceai.org";
      license = lib.licenses.asl20;
      mainProgram = "spiced";
      maintainers = [];
    };
  }
