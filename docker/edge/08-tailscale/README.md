# Tailscale client (`edge-vps`)

Doco-CD-managed Tailscale client that joins the VPS host itself to our
Headscale control server as `edge-vps.tail.goyangi.io`. It runs with host
networking so the host's own listeners are reachable over the tailnet.

- Auth: interactive Headscale OIDC. No 1Password auth key is used. After the
  container starts, run `mise run //docker/edge:tailscale-login`, open the
  printed login URL and complete OIDC.
- State: `tailscale-state` named volume is the node credential; losing it
  requires rerunning the login task.
- `TS_ACCEPT_DNS=false` keeps the VPS host resolver untouched; MagicDNS is not
  installed on the host from this container.
- Runs `--accept-routes` so the VPS can reach the home subnets advertised by
  the approved tailnet routers. No routes/exit node are advertised from here.
