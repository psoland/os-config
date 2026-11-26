{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  fetchPnpmDeps,
  makeWrapper,
  nodejs_24,
  nodejs-slim_24,
  pnpm_11,
  pnpmConfigHook,
  src,
}:
let
  # DSH rejects older Node patch releases; retire this once nixpkgs catches up.
  node =
    if lib.versionAtLeast nodejs_24.version "24.22.3" then
      nodejs_24
    else
      nodejs_24.override {
        nodejs-slim = nodejs-slim_24.overrideAttrs {
          version = "24.22.3";
          src = fetchurl {
            url = "https://nodejs.org/dist/v24.22.3/node-v24.22.3.tar.xz";
            hash = "sha256-SMo6qKmwITM1aSLvT8gCAOAFmMgKTvRG98OaRZIiWT0=";
          };
        };
      };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "deepseek-harness";
  version = "0.2.3-alpha.2";

  inherit src;

  DSH_CLIENT_COMMIT_HASH = builtins.substring 0 7 src.rev;

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-5eUkgQcMw6d6+yTzJMZgIYYeC/8RtfgIXnkEn+1a8HY=";
  };

  nativeBuildInputs = [
    makeWrapper
    node
    stdenv.cc
    pnpm_11
    pnpmConfigHook
  ];

  dontPatchShebangs = true;
  # Keep upstream's multi-platform native prebuilds, including signed binaries.
  dontStrip = true;
  dontPatchELF = true;

  buildPhase = ''
    runHook preBuild
    pnpm run build:artifacts
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/deepseek-harness" "$out/bin"
    cp -a . "$out/lib/deepseek-harness"

    # Loader plugins resolve workspace packages from the repository root.
    # pnpm only links those packages through its internal virtual store.
    rm -rf "$out/lib/deepseek-harness/node_modules/@deepseek-ai"
    mkdir "$out/lib/deepseek-harness/node_modules/@deepseek-ai"
    for package in node_modules/.pnpm/node_modules/@deepseek-ai/*; do
      name="$(basename "$package")"
      # Workspace links and published npm packages have different relative
      # layouts inside pnpm's store. Resolve both from the source root.
      target="$(realpath --relative-to="$PWD" "$package")"
      case "$target" in
        ../*|/*) echo "Dependency escapes the source root: $package" >&2; exit 1 ;;
      esac
      ln -s "$out/lib/deepseek-harness/$target" \
        "$out/lib/deepseek-harness/node_modules/@deepseek-ai/$name"
    done

    makeWrapper ${node}/bin/node "$out/bin/dsh" \
      --add-flags "--expose-internals" \
      --add-flags "$out/lib/deepseek-harness/apps/cli/lib/bin.js"

    runHook postInstall
  '';

  meta = {
    description = "Plugin-based agent harness from DeepSeek AI";
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    license = lib.licenses.mit;
    mainProgram = "dsh";
    platforms = lib.platforms.unix;
  };
})
