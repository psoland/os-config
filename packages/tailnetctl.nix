{
  writeShellApplication,
  caddy,
  coreutils,
  diffutils,
  gnused,
  iproute2,
  settingsFile,
}:

let
  settings = builtins.fromJSON (builtins.readFile settingsFile);
in
writeShellApplication {
  name = "tailnetctl";
  runtimeInputs = [
    caddy
    coreutils
    diffutils
    gnused
    iproute2
  ];
  runtimeEnv = {
    # Space-separated; the first zone is the default for bare names.
    TAILNET_ZONES = builtins.concatStringsSep " " settings.zones;
    TAILNET_ROUTES_DIR = settings.routesDir;
  };
  text = builtins.readFile ../hosts/spark/services/tailnet/tailnetctl.sh;
}
