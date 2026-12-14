{
  lib,
  buildNpmPackage,
}:
let
  manifest = builtins.fromJSON (builtins.readFile ./pi-subagents/package.json);
in
buildNpmPackage {
  pname = "pi-subagents";
  version = manifest.dependencies.pi-subagents;
  src = ./pi-subagents;
  npmDepsHash = "sha256-b7Y2b1sXGmg/1mCsL7IY+hhMpMiBrdbB3j8dmJzxA2E=";

  # Resolve Pi's peers from the running host, not from a second npm copy of Pi.
  npmFlags = [
    "--legacy-peer-deps"
    "--ignore-scripts"
  ];
  dontNpmBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib"
    cp -r node_modules "$out/lib/"
    runHook postInstall
  '';

  meta = {
    description = "Upstream subagent delegation and workflow extension for Pi";
    homepage = "https://github.com/nicobailon/pi-subagents";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
  };
}
