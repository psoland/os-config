# shellcheck shell=bash
# Read local status directly; delegate only route writes to the privileged helper.
set -euo pipefail

read -r -a zones <<<"${TAILNET_ZONES:?}"
routes="${TAILNET_ROUTES_DIR:?}"
helper="${TAILNET_ADMIN_HELPER:?}"
unit=mujo-tailnet-caddy.service

usage() {
  cat >&2 <<EOF
Usage: tailnetctl <command> [args]

  add <name|host> <port>     Serve https://<host> from 127.0.0.1:<port>
  rm [--stop] <name|host>    Remove a service route (--stop also stops your listener)
  ls                         List service routes and whether their port is listening
  status                     Show the proxy's systemd status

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

route_host() {
  local host="${1##*/}"
  if [[ "$1" != "$routes/sites/"* ]]; then host="${host%.caddy}"; fi
  printf '%s\n' "$host"
}

route_port() {
  sed -n 's/^[[:space:]]*reverse_proxy 127\.0\.0\.1:\([0-9]*\)$/\1/p' "$1"
}

route_file_for_input() {
  local host="$1" zone
  [[ "$host" == *.* ]] || host="$host.${zones[0]}"
  for zone in "${zones[@]}"; do
    if [[ "${host#*.}" == "$zone" ]]; then
      printf '%s\n' "$routes/$host.caddy"
      return 0
    fi
  done
  for zone in "${zones[@]}"; do
    if [[ "$host" == *."$zone" ]]; then
      printf '%s\n' "$routes/sites/$host"
      return 0
    fi
  done
  return 1
}

hosts_using_port() {
  local target_port="$1" file port
  local -a files
  shopt -s nullglob
  files=("$routes"/*.caddy "$routes/sites"/*)
  for file in "${files[@]}"; do
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    port="$(route_port "$file" || true)"
    if [ "$port" = "$target_port" ]; then
      route_host "$file"
    fi
  done
}

parse_listener_procs() {
  printf '%s\n' "$1" \
    | sed -n 's/.*users:((\(.*\))).*/\1/p' \
    | tr ')' '\n' \
    | sed -n 's/^[^"]*"\([^"]*\)",pid=\([0-9][0-9]*\),.*/\2 \1/p' \
    | sort -u -k1,1n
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
    host="$(route_host "$file")"
    port="$(route_port "$file")"
    if [ -n "$port" ] && listening "$port"; then state=up; else state=down; fi
    printf 'https://%-32s 127.0.0.1:%-6s %s\n' "$host" "${port:-?}" "$state"
  done
}

cmd_rm() {
  local stop=0 target="" arg
  for arg in "$@"; do
    case "$arg" in
      --stop)
        [ "$stop" -eq 0 ] || usage
        stop=1
        ;;
      -*) usage ;;
      *)
        [ -z "$target" ] || usage
        target="$arg"
        ;;
    esac
  done
  [ -n "$target" ] || usage

  local file="" port=""
  if file="$(route_file_for_input "$target")" && [ -f "$file" ] && [ ! -L "$file" ]; then
    port="$(route_port "$file" || true)"
  fi

  run_admin rm "$target"

  [ -n "$port" ] || return 0

  local ss_out
  ss_out="$(ss -H -ltnp "sport = :$port" 2>/dev/null || true)"
  if [ -z "$ss_out" ]; then
    if [ "$stop" -eq 1 ]; then
      echo "tailnetctl: nothing is listening on port $port." >&2
    fi
    return 0
  fi

  local -a shared=()
  local other
  while IFS= read -r other; do
    [ -n "$other" ] && shared+=("$other")
  done < <(hosts_using_port "$port")

  if [ "${#shared[@]}" -gt 0 ]; then
    if [ "$stop" -eq 1 ]; then
      echo "tailnetctl: warning: port $port is still used by ${shared[*]}; not stopping the server." >&2
    else
      echo "tailnetctl: note: port $port is still used by ${shared[*]}; server left running." >&2
    fi
    return 0
  fi

  local -a pids=() descs=()
  local pid name
  while IFS=' ' read -r pid name; do
    [ -n "$pid" ] || continue
    pids+=("$pid")
    descs+=("${name} (PID ${pid})")
  done < <(parse_listener_procs "$ss_out")

  if [ "${#pids[@]}" -eq 0 ]; then
    if [ "$stop" -eq 1 ]; then
      echo "tailnetctl: warning: something is still listening on port $port, but its process is not owned by you (or PID unavailable); not stopping it." >&2
    else
      echo "tailnetctl: warning: a process is still listening on port $port (not owned by you, or PID unavailable)." >&2
    fi
    return 0
  fi

  local summary
  summary="$(printf '%s, ' "${descs[@]}")"
  summary="${summary%, }"

  if [ "$stop" -eq 0 ]; then
    echo "tailnetctl: warning: server is still running on port $port: $summary." >&2
    echo "tailnetctl: stop it with: kill ${pids[*]}  (or use 'tailnetctl rm --stop <name>')" >&2
    return 0
  fi

  kill -TERM "${pids[@]}" 2>/dev/null || true
  local i
  for ((i = 0; i < 20; i++)); do
    if ! listening "$port"; then
      echo "Stopped server on port $port ($summary)"
      return 0
    fi
    sleep 0.1
  done
  echo "tailnetctl: warning: sent SIGTERM to $summary, but port $port is still listening." >&2
}

case "${1:-}" in
  add)
    [ "$#" -eq 3 ] || usage
    run_admin "$@"
    listening "$3" || echo "tailnetctl: warning: nothing is listening on port $3 yet." >&2
    ;;
  rm|remove) shift; cmd_rm "$@" ;;
  ls|list) [ "$#" -eq 1 ] || usage; cmd_ls ;;
  status) [ "$#" -eq 1 ] || usage; systemctl status --no-pager "$unit" ;;
  *) usage ;;
esac
