# Temporary pin for OpenCode 2.5.1 (enables google-ai-plan / gemini-4-neon).
# Revert this commit once NixOS/nixpkgs#602310 reaches nixpkgs-unstable.
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  glibc,
}:

let
  version = "2.5.1";
  platforms = {
    aarch64-linux = {
      name = "linux-arm64";
      hash = "sha256-ydQUJVOesl1VJw75erjqJCdfUz000usIznEB+0EgexQ=";
    };
    x86_64-linux = {
      name = "linux-x64-baseline";
      hash = "sha256-qImaAcehDB1X0DeWCR5D0dctdItrgXybSAboM3jgq1M=";
    };
    aarch64-darwin = {
      name = "darwin-arm64";
      hash = "sha256-/sa675IrN84Ob5uLwB+hWnRQkaxMp4DS7d4ZFzBw6kc=";
    };
  };
  platform =
    platforms.${stdenvNoCC.hostPlatform.system}
      or (throw "opencode is unsupported on ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "opencode";
  inherit version;

  src = fetchurl {
    url = "https://registry.npmjs.org/@opencode/cli-${platform.name}/-/cli-${platform.name}-${version}.tgz";
    inherit (platform) hash;
  };

  sourceRoot = "package";
  dontBuild = true;
  # Preserve the official native executable, including its macOS signature.
  dontStrip = true;
  nativeBuildInputs = lib.optionals stdenvNoCC.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenvNoCC.hostPlatform.isLinux [ glibc ];

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/opencode "$out/bin/opencode"
    runHook postInstall
  '';

  meta = {
    description = "OpenCode coding agent";
    homepage = "https://opencode.ai/v2/docs";
    license = lib.licenses.mit;
    mainProgram = "opencode";
    platforms = builtins.attrNames platforms;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
