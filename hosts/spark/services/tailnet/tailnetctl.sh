# shellcheck shell=bash
# Read local status directly; delegate only route writes to the privileged helper.
set -euo pipefail

routes="${TAILNET_ROUTES_DIR:?}"
helper="${TAILNET_ADMIN_HELPER:?}"
unit=mujo-tailnet-caddy.service

usage() {
  cat >&2 <<EOF
Usage: tailnetctl <command> [args]

  add <name|host> <port>   Serve https://<host> from 127.0.0.1:<port>
  rm <name|host>           Remove a service route
  ls                       List service routes and whether their port is listening
  status                   Show the proxy's systemd status

A bare name uses the first configured domain; full hostnames can be nested.
Configured domains: $TAILNET_ZONES
After one admin installation, route changes do not prompt for a password.
EOF
  exit 2
}

die() { printf 'tailnetctl: %s\n' "$*" >&2; exit 1; }

run_admin() {
  [ -x "$helper" ] || die 'route helper is missing; install or upgrade the system proxy first'
  sudo -n -- "$helper" "$@"
}

listening() {
  [ -n "$(ss -H -ltn "sport = :$1" 2>/dev/null)" ]
}

cmd_ls() {
  [ -d "$routes" ] || die "$routes does not exist; install the proxy first"
  local file host port state
  local -a files
  shopt -s nullglob
  files=("$routes"/*.caddy "$routes/sites"/*)
  if [ "${#files[@]}" -eq 0 ]; then
    echo 'No services. Add one with: tailnetctl add <name> <port>'
    return
  fi
  for file in "${files[@]}"; do
    host="${file##*/}"
    if [[ "$file" != "$routes/sites/"* ]]; then host="${host%.caddy}"; fi
    port="$(sed -n 's/^[[:space:]]*reverse_proxy 127\.0\.0\.1:\([0-9]*\)$/\1/p' "$file")"
    if [ -n "$port" ] && listening "$port"; then state=up; else state=down; fi
    printf 'https://%-32s 127.0.0.1:%-6s %s\n' "$host" "${port:-?}" "$state"
  done
}

case "${1:-}" in
  add)
    [ "$#" -eq 3 ] || usage
    run_admin "$@"
    listening "$3" || echo "tailnetctl: warning: nothing is listening on port $3 yet." >&2
    ;;
  rm|remove) [ "$#" -eq 2 ] || usage; run_admin rm "$2" ;;
  ls|list) [ "$#" -eq 1 ] || usage; cmd_ls ;;
  status) [ "$#" -eq 1 ] || usage; systemctl status --no-pager "$unit" ;;
  *) usage ;;
esac
