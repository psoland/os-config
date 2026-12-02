{
  writeShellApplication,
  caddy,
  coreutils,
  diffutils,
  gnused,
  gnugrep,
  iproute2,
  systemd,
  util-linux,
  settingsFile,
}:

let
  settings = builtins.fromJSON (builtins.readFile settingsFile);
  adminPath = "/nix/var/nix/gcroots/mujo-tailnet-proxy/bin/tailnetctl-admin";
  commonEnv = {
    TAILNET_ZONES = builtins.concatStringsSep " " settings.zones;
    TAILNET_ROUTES_DIR = settings.routesDir;
  };
  admin = writeShellApplication {
    name = "tailnetctl-admin";
    inheritPath = false;
    runtimeEnv = commonEnv;
    runtimeInputs = [ caddy coreutils diffutils gnugrep systemd util-linux ];
    text = builtins.readFile ../hosts/spark/services/tailnet/tailnetctl-admin.sh;
  };
in
writeShellApplication {
  name = "tailnetctl";
  runtimeInputs = [ coreutils gnused iproute2 ];
  runtimeEnv = commonEnv // { TAILNET_ADMIN_HELPER = adminPath; };
  passthru = { inherit admin adminPath; };
  text = builtins.readFile ../hosts/spark/services/tailnet/tailnetctl.sh;
}
