{ pkgs, self, ... }:

{
  # The proxy itself is a system service installed with hosts/spark/tailnet-proxy.sh.
  home.packages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.tailnet-proxy.tailnetctl ];
}
