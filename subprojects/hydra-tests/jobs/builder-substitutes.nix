# Model-output: Claude Opus 5.5
with import ./config.nix;
rec {
  cached = mkDerivation {
    name = "cached";
    builder = ./empty-dir-builder.sh;
  };

  uncached = mkDerivation {
    name = "uncached";
    builder = ./empty-dir-builder.sh;
  };

  dependent = mkDerivation {
    name = "dependent";
    builder = ./empty-dir-builder.sh;
    inherit cached uncached;
  };
}
