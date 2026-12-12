---
name: tailnetctl
description: Give a local app on Spark or ocmax a private HTTPS URL on the Tailscale tailnet, or list, remove, or troubleshoot existing routes with tailnetctl. Use for private app previews and sharing services within the tailnet.
---

# Manage private tailnet routes

Run `tailnetctl` on the same host as the app: the proxy forwards to that
host's `127.0.0.1`. If working remotely, use the `spark` or `ocmax` SSH alias.

| Host | Command | Domains |
| --- | --- | --- |
| `spark` | `tailnetctl` (or `~/.dotfiles/result-tailnet-proxy/bin/tailnetctl`) | `mujo.no` (default), `mujo.dev` |
| `ocmax` | `~/.dotfiles/result-tailnet-proxy/bin/tailnetctl` | `psoland.dev` (default) |

A bare name uses the default domain. Pass a full hostname to select a different
configured domain or a nested name such as `v2.preview.mujo.no`.

1. Identify the app's host, loopback port, and intended hostname. Check that the
   app responds on `127.0.0.1:<port>` and that any host allowlist accepts the
   intended hostname.
2. Run `tailnetctl ls` before adding a route. Reuse a matching route and check
   with the user before pointing an existing hostname at a different port.
3. Run `tailnetctl add <name-or-hostname> <port>`. The installed helper handles
   validation and reloads the proxy without a password prompt.
4. Check `tailnetctl ls` and request `https://<hostname>/` from a tailnet device
   with normal certificate verification. A new nested hostname may need time
   for certificate issuance. Share the verified URL.

Use `tailnetctl rm <name-or-hostname>` when asked to remove a route; verify with
`tailnetctl ls`. Removing a route does not stop the app by default, but warns if
a server is still listening on that port. Pass `--stop` (`tailnetctl rm --stop <name-or-hostname>`)
to also stop a listener you own when no other route shares the port.

## Access and troubleshooting

- Keep the app bound to loopback. Anyone who can reach the proxy on the tailnet
  can reach its routes, so use app authentication for narrower access. Nested
  hostnames can appear in public certificate transparency logs.
- `tailnetctl status` checks the proxy service. A proxy 404 means the hostname
  has no route; a 502 usually means the app is not answering on the loopback port.
- For missing helpers, DNS or certificate errors, and reload failures, see the
  private tailnet service sections in `~/.dotfiles/README.md`. Routine route
  changes do not require a rebuild or changes to DNS, firewall rules, or tokens.
