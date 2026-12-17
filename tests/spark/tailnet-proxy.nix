# No activation, credentials, certificate issuance, or Cloudflare requests:
# nix build --impure --no-link --file tests/spark/tailnet-proxy.nix
let
  flake = builtins.getFlake ("path:" + toString ../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
  inherit (pkgs) lib;
  bundle = flake.packages.aarch64-linux.tailnet-proxy;
  ocmaxBundle = flake.packages.aarch64-linux.ocmax-tailnet-proxy;
  spark = flake.homeConfigurations.spark.config;
  personalConfig = spark.xdg.configFile."caddy/Caddyfile".source;
  tailnetctl = lib.findFirst (p: (p.name or "") == "tailnetctl") null spark.home.packages;
  settings = lib.importJSON ../../config/tailnet/spark.json;
  zone = builtins.head settings.zones;
in
assert tailnetctl != null;
pkgs.runCommand "tailnet-proxy-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME" routes/sites
  ${bundle}/caddy list-modules | grep -Fx dns.providers.cloudflare
  test -x ${tailnetctl}/bin/tailnetctl

  test -x ${bundle}/bin/tailnetctl-admin
  test -x ${ocmaxBundle}/bin/tailnetctl-admin
  ${pkgs.caddy}/bin/caddy adapt --config ${personalConfig} --adapter caddyfile > personal.json

  # The production config must load with no routes and with a tailnetctl route.
  ${bundle}/caddy adapt --config ${bundle}/Caddyfile --adapter caddyfile > empty.json
  ${ocmaxBundle}/caddy adapt --config ${ocmaxBundle}/Caddyfile --adapter caddyfile > ocmax.json
  test -x ${ocmaxBundle}/bin/tailnetctl
  printf '%s\n' '@demo_${zone} host demo.${zone}' 'handle @demo_${zone} {' \
    '	reverse_proxy 127.0.0.1:3001' '}' > routes/demo.caddy
  printf '%s\n' 'demo.nagori.previews.${zone} {' \
    '	reverse_proxy 127.0.0.1:3002' '}' > routes/sites/demo.nagori.previews.${zone}
  sed "s|${settings.routesDir}|$PWD/routes|" ${bundle}/Caddyfile > Caddyfile
  ${bundle}/caddy adapt --config Caddyfile --adapter caddyfile > routed.json

  python - <<'PY'
  import json
  from pathlib import Path
  from urllib.parse import urlsplit

  # Keep both personal listeners private and clear of aiservices' HTTP and admin ports.
  personal = json.loads(Path('personal.json').read_text())
  [model_server] = personal['apps']['http']['servers'].values()
  [listener] = model_server['listen']
  admin = personal['admin']['listen']
  assert listener == urlsplit('${spark.dotfiles.clef.baseUrl}').netloc
  assert listener != admin
  for address in (listener, admin):
      host, port = address.rsplit(':', 1)
      assert host == '127.0.0.1' and int(port) not in (8000, 2019), address

  def server(name, settings):
      ip, zones = settings['tailscaleIPv4'], settings['zones']
      config = json.loads(Path(name).read_text())
      assert config['admin']['listen'] == 'unix//run/mujo-tailnet-caddy/admin.sock'
      dns = config['apps']['tls']['automation']['policies'][0]['issuers'][0]['challenges']['dns']
      assert dns['provider'] == {'name': 'cloudflare', 'api_token': '{env.CF_API_TOKEN}'}
      servers = config['apps']['http']['servers']
      assert len(servers) == 1
      server = next(iter(servers.values()))
      assert server['listen'] == [f'{ip}:443']
      assert server['protocols'] == ['h1', 'h2']
      assert server['automatic_https']['disable_redirects'] is True
      wildcard = [{'host': [f'*.{zone}' for zone in zones]}]
      site = next(route for route in server['routes'] if route['match'] == wildcard)
      exact = [route for route in server['routes'] if route is not site]
      return site['handle'][0]['routes'], exact

  spark = json.loads(Path('${../../config/tailnet/spark.json}').read_text())
  ocmax = json.loads(Path('${../../config/tailnet/ocmax.json}').read_text())
  for proxy, settings in [(Path('${bundle}'), spark), (Path('${ocmaxBundle}'), ocmax)]:
      assert (proxy / 'routes-dir').read_text().strip() == settings['routesDir']
      assert (proxy / 'route-user').read_text().strip() == settings['routeUser']
      sudoers = (proxy / 'sudoers').read_text().splitlines()
      assert [line for line in sudoers if not line.startswith('#')] == [
          settings['routeUser'] + ' ALL=(root) NOPASSWD: NOSETENV: /nix/var/nix/gcroots/mujo-tailnet-proxy/bin/tailnetctl-admin'
      ]

  [fallback], [] = server('empty.json', spark)
  assert fallback['handle'][0]['handler'] == 'subroute'
  routes, [nested] = server('routed.json', spark)
  assert len(routes) == 2
  assert routes[0]['match'] == [{'host': ['demo.${zone}']}]
  assert 'match' not in routes[-1], 'fallback must be ordered last'
  assert nested['match'] == [{'host': ['demo.nagori.previews.${zone}']}]
  assert nested['handle'][0]['routes'][0]['handle'][0]['upstreams'] == [{'dial': '127.0.0.1:3002'}]
  [fallback], [] = server('ocmax.json', ocmax)
  assert fallback['handle'][0]['handler'] == 'subroute'
  unit = Path('${bundle}/mujo-tailnet-caddy.service').read_text()
  for required in [
      'DynamicUser=true', 'AmbientCapabilities=CAP_NET_BIND_SERVICE',
      'ProtectHome=true', 'ProtectSystem=strict', 'NoNewPrivileges=true',
      'LoadCredential=cloudflare-token:/etc/mujo-tailnet/cloudflare-token',
  ]:
      assert required in unit, required
  assert '--environ' not in unit
  PY
  touch "$out"
''
