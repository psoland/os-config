{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  nodejs,
}:

let
  pin = (builtins.fromJSON (builtins.readFile ./pins.json)).varlock;
in
stdenvNoCC.mkDerivation {
  pname = "varlock";
  inherit (pin) version;

  src = fetchurl pin.sources.default;

  sourceRoot = "package";
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/varlock" "$out/bin"
    cp -R . "$out/lib/varlock"
    makeWrapper ${nodejs}/bin/node "$out/bin/varlock" \
      --add-flags "$out/lib/varlock/bin/cli.js"
    runHook postInstall
  '';

  meta = {
    description = "Schema-validated environment variable loader and CLI";
    homepage = "https://varlock.dev";
    license = lib.licenses.mit;
    mainProgram = "varlock";
    platforms = lib.platforms.unix;
  };
}
