{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
  stdenv,
}:
rustPlatform.buildRustPackage {
  pname = "rex-typst";
  version = "0.1.0-unstable-2026-11-16";

  src = fetchFromGitHub {
    owner = "CiaranMcDonnell";
    repo = "rex-typst";
    rev = "46232020a090c8f9de9271620e6000af3d3fdb0c";
    hash = "sha256-16DoWnuZ/V3mWxgNQ8O6D3TTakaMPjvROA/EYlS6V+0=";
  };
  cargoHash = "sha256-CGl9WXlKRYHxa7r7AdWwCP7d3m7cQEZYZrWHiUerHA8=";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ pkg-config ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ openssl ];

  postInstall = ''
    install -Dm644 rex/rex-typst.lua "$out/share/rex/rex-typst.lua"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test "$("$out/bin/rex-typst" --version)" = "rex-typst 0.1.0"
    runHook postInstallCheck
  '';

  meta = {
    description = "Live Typst preview in a Rex pane using kitty graphics";
    homepage = "https://github.com/CiaranMcDonnell/rex-typst";
    # Upstream does not currently declare a license.
    license = lib.licenses.unfree;
    mainProgram = "rex-typst";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
