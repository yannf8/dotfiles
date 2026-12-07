{ lib, stdenvNoCC, makeWrapper, python3, src }:
# metric-x, the fake mission-control dashboard (github.com/yannf8/metric-x).
# It's standard-library Python, so building it is copying its modules and
# pointing a `metric-x` command at them with Nix's Python.
stdenvNoCC.mkDerivation {
  pname = "metric-x";
  version = "0-unstable-${src.shortRev or "local"}";
  inherit src;

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/metric-x
    cp metric_x.py mx_*.py $out/share/metric-x/
    makeWrapper ${python3.interpreter} $out/bin/metric-x \
      --add-flags $out/share/metric-x/metric_x.py
    runHook postInstall
  '';

  # Draw a few frames off-screen, so a broken version fails the rebuild
  # instead of the first launch.
  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/metric-x --list | grep -q orbital
    COLUMNS=120 LINES=40 $out/bin/metric-x --frames 30 --seed 1 > /dev/null
  '';

  meta = {
    description = "A fake mission-control dashboard for your terminal";
    license = lib.licenses.mit;
    mainProgram = "metric-x";
    platforms = lib.platforms.unix;
  };
}
