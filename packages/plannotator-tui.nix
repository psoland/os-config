{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  zlib,
}:
let
  version = "0.12.0";
  platforms = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-cwidUz0yz5UiwGCB7laIrGkV/K2VnLrgD1rmw/qYh0E=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-gnu";
      hash = "sha256-8mgONRxm0x5f5jTID2L3/Lnij6/e4K80sQKEcfyXKJA=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-CL4upuQlrzLFbK3XuWVVoaDgg/lM/H6xryvwlJTyxZg=";
    };
  };
  platform =
    platforms.${stdenvNoCC.hostPlatform.system}
      or (throw "plannotator-tui is unsupported on ${stdenvNoCC.hostPlatform.system}");
  needsPatching = stdenvNoCC.hostPlatform.system == "aarch64-linux";
in
stdenvNoCC.mkDerivation {
  pname = "plannotator-tui";
  inherit version;

  src = fetchurl {
    url = "https://github.com/plannotator/plannotator-tui/releases/download/v${version}/plannotator-tui-${platform.target}";
    inherit (platform) hash;
  };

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
    test "$("$out/bin/plannotator-tui" --version)" = "plannotator-tui ${version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Annotate Markdown and review diffs in the terminal";
    homepage = "https://github.com/plannotator/plannotator-tui";
    license = lib.licenses.mit;
    mainProgram = "plannotator-tui";
    platforms = builtins.attrNames platforms;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
