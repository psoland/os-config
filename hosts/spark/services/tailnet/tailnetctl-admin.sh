# shellcheck shell=bash
# Privileged route edits. The Nix launcher pins PATH, zones and the route directory.
set -euo pipefail
umask 077
export LC_ALL=C

read -r -a zones <<<"${TAILNET_ZONES:?}"
routes="${TAILNET_ROUTES_DIR:?}"
unit=mujo-tailnet-caddy.service
marker='# Managed by tailnetctl'

die() { printf 'tailnetctl: %s\n' "$*" >&2; exit 1; }

resolve_host() {
  local input="$1" label='[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?' zone
  host="$input"
  [[ "$host" == *.* ]] || host="$host.${zones[0]}"
  [[ "${#host}" -le 253 && "$host" =~ ^$label(\.$label)+$ ]] \
    || die "invalid hostname '$input' (expected lowercase DNS labels)"

  # Keep existing first-level snippets under the wildcard site. Deeper names
  # need their own HTTPS sites so Caddy manages exact-host certificates.
  for zone in "${zones[@]}"; do
    if [[ "${host#*.}" == "$zone" ]]; then
      route_file="$host.caddy"
      return
    fi
  done
  for zone in "${zones[@]}"; do
    if [[ "$host" == *."$zone" ]]; then
      route_file="sites/$host"
      return
    fi
  done
  die "'$input' is not beneath a configured zone (${zones[*]})"
}

case "${1:-}" in
  add)
    [ "$#" -eq 3 ] || die 'expected: add <name|host> <port>'
    port="$3"
    [[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] || die 'invalid port'
    ((port <= 65535)) || die 'invalid port'
    ;;
  rm) [ "$#" -eq 2 ] || die 'expected: rm <name|host>' ;;
  *) die 'only add and rm are supported' ;;
esac
resolve_host "$2"
[ "$(id -u)" = 0 ] || die 'route helper must run as root'
for directory in "$routes" "$routes/sites"; do
  if [ ! -d "$directory" ] || [ -L "$directory" ] || [ "$(stat -c '%u:%a' -- "$directory")" != 0:755 ]; then
    die "$directory must be a root-owned directory with mode 0755"
  fi
done

# Serialize validation, replacement, reload and rollback. Keep the lock on the
# directory itself so it cannot be replaced between requests.
exec {lock_fd}<"$routes"
flock -x "$lock_fd"
work="$(mktemp -d -- "$routes/.tailnetctl.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
mkdir -p -- "$work/routes/sites"
target="$routes/$route_file"
previous="$work/previous.caddy"
if [ -e "$target" ] || [ -L "$target" ]; then
  if [ -L "$target" ] || [ ! -f "$target" ] || ! grep -Fxq -- "$marker" "$target"; then
    die "refusing to change an unmanaged route for '$host'"
  fi
  cp -- "$target" "$previous"
fi

if [ "$1" = add ]; then
  if [[ "$route_file" == sites/* ]]; then
    cat >"$work/new.caddy" <<EOF
$marker
$host {
	reverse_proxy 127.0.0.1:$port
}
EOF
  else
    matcher="${host//./_}"
    cat >"$work/new.caddy" <<EOF
$marker
@$matcher host $host
handle @$matcher {
	reverse_proxy 127.0.0.1:$port
}
EOF
  fi
  if [ -f "$previous" ] && cmp -s -- "$work/new.caddy" "$previous"; then
    echo "https://$host already routes to 127.0.0.1:$port"
    exit 0
  fi
  cp -- "$work/new.caddy" "$work/routes/$route_file"
else
  [ -f "$previous" ] || die "no route for '$host'"
fi

# Check the complete route set without starting a listener or requesting TLS.
shopt -s nullglob
for file in "$routes"/*.caddy "$routes/sites"/*; do
  [ "$file" != "$target" ] || continue
  if [ -L "$file" ] || [ ! -f "$file" ]; then
    die "unexpected route file: $file"
  fi
  cp -- "$file" "$work/routes/${file#"$routes/"}"
done
sites=""
for zone in "${zones[@]}"; do sites+="${sites:+, }*.$zone"; done
cat >"$work/Caddyfile" <<EOF
{
	admin off
	auto_https off
}

$sites {
	import $work/routes/*.caddy
	handle {
		respond 404
	}
}

import $work/routes/sites/*
EOF
caddy validate --config "$work/Caddyfile" --adapter caddyfile >"$work/validate.log" 2>&1 \
  || die 'resulting routes are invalid; no changes applied'

if [ "$1" = add ]; then
  chmod 0644 -- "$work/new.caddy"
  mv -fT -- "$work/new.caddy" "$target"
else
  rm -- "$target"
fi
if systemctl is-active --quiet "$unit"; then
  if ! systemctl reload "$unit"; then
    if [ -f "$previous" ]; then
      chmod 0644 -- "$previous"
      mv -fT -- "$previous" "$target"
    else
      rm -- "$target"
    fi
    systemctl reload "$unit" || true
    die "reload failed; restored the previous route for '$host'"
  fi
else
  echo "tailnetctl: $unit is not running; the change applies when it starts." >&2
fi
if [ "$1" = add ]; then
  echo "https://$host -> 127.0.0.1:$port"
else
  echo "Removed https://$host"
fi
