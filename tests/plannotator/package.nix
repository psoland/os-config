# nix build --impure --no-link --file tests/plannotator/package.nix
# Runs the native CLI, evaluates all hosts, and checks every release artifact.
let
  flake = builtins.getFlake ("path:" + toString ../..);
  inherit (flake.inputs.nixpkgs) lib;
  pkgs = flake.inputs.nixpkgs.legacyPackages.${builtins.currentSystem};
  package = flake.packages.${builtins.currentSystem}.plannotator-tui;
  homes = builtins.map (home: home.config) (builtins.attrValues flake.homeConfigurations) ++ [
    flake.darwinConfigurations.pettersoland-mac.config.home-manager.users.pettersoland
  ];
  configured =
    home:
    let
      packages = lib.filter (p: (p.pname or "") == "plannotator-tui") home.home.packages;
      expected = flake.packages.${(builtins.head packages).system}.plannotator-tui;
    in
    builtins.length packages == 1 && (builtins.head packages).drvPath == expected.drvPath;
  artifact =
    system:
    (flake.inputs.nixpkgs.legacyPackages.${system}.callPackage ../../packages/plannotator-tui.nix {
      # Fetch foreign artifacts on the native builder without cross-compilation.
      fetchurl = pkgs.fetchurl;
    }).src;
in
assert lib.all configured homes;
assert package.version == "0.12.0";
assert package.meta.mainProgram == "plannotator-tui";
assert flake.packages.x86_64-linux.plannotator-tui.dontFixup;
assert flake.packages.aarch64-darwin.plannotator-tui.dontFixup;
assert !flake.packages.aarch64-linux.plannotator-tui.dontFixup;
pkgs.runCommand "plannotator-tui-package-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state"
  mkdir -p "$HOME"
  test "$(${package}/bin/plannotator-tui --version)" = 'plannotator-tui ${package.version}'
  ${package}/bin/plannotator-tui config > config.toml
  cat > plan.md <<'PLAN'
  # Package smoke test

  Review this installation.
  PLAN
  ${package}/bin/plannotator-tui --annotate plan.md 'Review this installation.' 'Package works.'
  ${package}/bin/plannotator-tui --export plan.md > feedback.md
  grep -F 'Package works.' feedback.md
  ${package}/bin/plannotator-tui --snapshot plan.md > snapshot.txt
  grep -F 'Package smoke test' snapshot.txt
  python - <<'PY'
  import struct

  def elf_machine(path):
      with open(path, "rb") as binary:
          header = binary.read(20)
      assert header[:6] == b"\x7fELF\x02\x01", "Expected little-endian ELF64"
      return struct.unpack_from("<H", header, 18)[0]

  assert elf_machine("${artifact "x86_64-linux"}") == 62
  assert elf_machine("${artifact "aarch64-linux"}") == 183
  with open("${artifact "aarch64-darwin"}", "rb") as binary:
      magic, cpu = struct.unpack("<II", binary.read(8))
      assert magic == 0xfeedfacf and cpu == 0x0100000c, "Expected Apple Silicon Mach-O"
  PY
  touch "$out"
''
