let
  rustTargets = {
    aarch64-darwin = "aarch64-apple-darwin";
    aarch64-linux = "aarch64-unknown-linux-gnu";
    x86_64-linux = "x86_64-unknown-linux-gnu";
  };
  verusTargets = {
    aarch64-darwin = "arm64-macos";
    aarch64-linux = "arm64-linux";
    x86_64-linux = "x86-linux";
  };

  latest = repo: let
    url = "https://api.github.com/repos/${repo}/releases/latest";
  in
    builtins.fromJSON (builtins.readFile (builtins.fetchurl url));

  pin = release: targets: filename: let
    version = builtins.elemAt (builtins.match "(release/|v)(.+)" release.tag_name) 1;
    assets = builtins.groupBy (asset: asset.name) release.assets;
    archive = _: target: let
      name = filename version target;
      asset = builtins.head assets.${name};
    in {
      url = asset.browser_download_url;
      sha256 = builtins.head (builtins.match "sha256:([a-f0-9]{64})" asset.digest);
    };
  in {
    inherit version;
    archives = builtins.mapAttrs archive targets;
  };

  verus = latest "verus-lang/verus";
  origin = {
    type = "github";
    owner = "verus-lang";
    repo = "verus";
  };
  src = builtins.fetchTree (origin // {ref = verus.tag_name;});
in {
  korsai = pin (latest "PfauLabs/korsai") rustTargets (v: t: "korsai-${v}-${t}.tar.gz");
  tsuka = pin (latest "PfauLabs/tsuka") rustTargets (_: t: "tsuka-${t}.tar.gz");
  verus =
    (pin verus verusTargets (v: t: "verus-${v}-${t}.zip"))
    // {
      source = origin // {inherit (src) rev narHash lastModified;};
    };
}
