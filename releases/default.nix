pkgs: attrs: let
  inherit (pkgs) stdenv lib;
  inherit (attrs) pname;
  inherit ((lib.importJSON ./releases.json).${pname}) version archives;
  linuxOnly = lib.optional stdenv.hostPlatform.isLinux;
in
  stdenv.mkDerivation (attrs
    // {
      inherit version;
      src = pkgs.fetchurl archives.${stdenv.hostPlatform.system};
      nativeBuildInputs = linuxOnly pkgs.autoPatchelfHook ++ attrs.nativeBuildInputs or [];
      buildInputs = linuxOnly stdenv.cc.cc.lib ++ attrs.buildInputs or [];
      dontStrip = true;
      nativeInstallCheckInputs = [pkgs.versionCheckHook];
      doInstallCheck = true;
      meta =
        {
          mainProgram = pname;
          platforms = builtins.attrNames archives;
          license = lib.licenses.mit;
        }
        // attrs.meta;
    })
