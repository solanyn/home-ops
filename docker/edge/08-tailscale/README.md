# Tailscale client (`edge-vps`)

Doco-CD-managed Tailscale client that joins the VPS host itself to our
Headscale control server as `edge-vps.tail.goyangi.io`. It runs with host
networking so the host's own listeners are reachable over the tailnet.

- Auth key: single-use Headscale key from 1Password
  `op://kubernetes/headscale-nodes/TAILSCALE_AUTHKEY_VPS` (owned by `andrew`,
  untagged). Doco-CD resolves it as `TAILSCALE_AUTHKEY_VPS`.
- State: `tailscale-state` named volume; losing it only requires re-issuing a
  key and re-joining.
- `TS_ACCEPT_DNS=false` keeps the VPS host resolver untouched; MagicDNS is not
  installed on the host from this container.
- Runs `--accept-routes` so the VPS can reach the home subnets advertised by
  the approved tailnet routers. No routes/exit node are advertised from here.
