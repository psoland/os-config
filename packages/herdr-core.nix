{
  lib,
  stdenvNoCC,
  fetchurl,
}:
let
  pin = (builtins.fromJSON (builtins.readFile ./pins.json)).herdr-core;
  source =
    pin.sources.${stdenvNoCC.hostPlatform.system}
      or (throw "herdr-core is unsupported on ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "herdr-core";
  inherit (pin) version;

  src = fetchurl source;

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  # Linux releases are static. Preserve the signed macOS bundle and executable
  # byte-for-byte instead of stripping, patching, or ad-hoc re-signing them.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share/licenses/herdr-core"
    ${
      if stdenvNoCC.hostPlatform.isDarwin then
        ''
          mkdir -p "$out/Applications"
          cp -R "Herdr Core.app" "$out/Applications/"
          ln -s "../Applications/Herdr Core.app/Contents/MacOS/herdr-core" "$out/bin/herdr-core"
        ''
      else
        ''
          install -m755 herdr-core "$out/bin/herdr-core"
        ''
    }
    ln -s herdr-core "$out/bin/hc"
    install -m644 LICENSE THIRD-PARTY-NOTICES "$out/share/licenses/herdr-core/"
    runHook postInstall
  '';

  meta = {
    description = "Persistent terminal runtime for Herdr desktop and mobile clients";
    homepage = "https://herdr.dev/core/";
    license = lib.licenses.asl20;
    mainProgram = "hc";
    platforms = builtins.attrNames pin.sources;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
