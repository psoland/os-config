{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  zlib,
}:
let
  pin = (builtins.fromJSON (builtins.readFile ./pins.json)).plannotator-tui;
  source =
    pin.sources.${stdenvNoCC.hostPlatform.system}
      or (throw "plannotator-tui is unsupported on ${stdenvNoCC.hostPlatform.system}");
  needsPatching = stdenvNoCC.hostPlatform.system == "aarch64-linux";
in
stdenvNoCC.mkDerivation {
  pname = "plannotator-tui";
  inherit (pin) version;

  src = fetchurl source;

  dontUnpack = true;
  dontBuild = true;
  # Preserve the signed macOS executable and the static musl release unchanged.
  dontFixup = !needsPatching;
  dontStrip = true;
  nativeBuildInputs = lib.optionals needsPatching [ autoPatchelfHook ];
  buildInputs = lib.optionals needsPatching [
    stdenv.cc.cc.lib
    zlib
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/plannotator-tui"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test "$("$out/bin/plannotator-tui" --version)" = "plannotator-tui ${pin.version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Annotate Markdown and review diffs in the terminal";
    homepage = "https://github.com/plannotator/plannotator-tui";
    license = lib.licenses.mit;
    mainProgram = "plannotator-tui";
    platforms = builtins.attrNames pin.sources;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
