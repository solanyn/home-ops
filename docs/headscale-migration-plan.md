# Migration: Tailscale SaaS tailnet -> self-hosted Headscale

Status: **proposed**, decisions pending. Written 2026-12-23 against Headscale
`v0.29.8` / Headplane `0.8.3` on the edge VPS and the live tailnet
`tail322e56.ts.net`.

## Where we are

The Headscale control plane is live and verified with a real Tailscale client
(`1.104.7`): a throwaway node enrolled, received `100.64.0.1`, and was handed a
DERP map containing only our own region (`999 headscale`, `139.99.135.40`,
DERP 443 / STUN 3478). `tailscale netcheck` from that node reported _Nearest
DERP: Headscale Embedded DERP_, so the relay path works for real clients, not
just probes. The test node and user were removed afterwards.

The VPS is 3.5 ms from home, so our DERP is well placed for Australian clients —
better than the `syd` region every device currently relays through.

## Inventory: every device on the current tailnet

Read from the UCG's own `tailscale status --json`. All 13 nodes currently relay
through Tailscale's `syd` DERP region (no device has a direct path).

| Node                    | OS                    | Online                       | Tailnet IP      | Role / notes                                                                                                                                                                                                                                                              |
| ----------------------- | --------------------- | ---------------------------- | --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| UCGULT (UCG Ultra)      | linux, client 1.106.6 | yes                          | 100.91.167.106  | The router. Offers exit node; advertises `10.0.0.0/24`; `ip_forward=1`; `tailscaled` is active with `tailscale0` up (SierraSoftworks community install)                                                                                                                   |
| home-cluster-connector  | linux                 | yes                          | 100.105.183.64  | Kubernetes operator Connector (tag:k8s). Subnet router for `10.42.0.0/16`, `10.43.0.0/16`, `192.168.1.0/24`, `192.168.42.0/24`, `192.168.69.0/24`                                                                                                                         |
| dns                     | linux                 | yes                          | 100.64.89.0     | Kubernetes operator DNS proxy (tag:k8s). Current tailnet split-DNS target for `goyangi.io`                                                                                                                                                                                |
| k8s                     | linux                 | yes                          | 100.70.112.58   | The operator itself (tag:k8s-operator)                                                                                                                                                                                                                                    |
| macmini                 | macOS 1.98.5          | yes                          | 100.118.214.113 | `mac.internal` — the workstation bridge                                                                                                                                                                                                                                   |
| EMB-X4CF1WG7            | macOS                 | yes                          | 100.99.15.15    | Employer-managed work MacBook                                                                                                                                                                                                                                             |
| truenas-scale           | linux                 | yes (saw it offline earlier) | 100.79.186.58   | The NAS. `tailscaled --statedir=/var/lib/tailscale` under a supervisor that re-runs `tailscale up --accept-dns=true --accept-routes`; not the TrueNAS `tailscale.config` service (that method does not exist), no systemd unit or k3s pod found — supervisor unidentified |
| truenas-central         | linux                 | yes                          | 100.70.59.95    | Second TrueNAS host                                                                                                                                                                                                                                                       |
| apple-tv                | tvOS                  | yes                          | 100.94.73.25    |                                                                                                                                                                                                                                                                           |
| Thor                    | android               | yes                          | 100.81.80.40    |                                                                                                                                                                                                                                                                           |
| AYN Thor                | android               | no                           | 100.71.66.66    | Handheld                                                                                                                                                                                                                                                                  |
| localhost               | iOS                   | no                           | 100.104.52.64   | Phone                                                                                                                                                                                                                                                                     |
| UCGULT also offers exit | —                     | —                            | —               | Gateway is an exit-node candidate; the cluster Connector is not                                                                                                                                                                                                           |

## Target architecture

- **Control plane**: Headscale on the VPS (live). DERP: our own region only.
- **Subnet routing, by owner**: the gateway advertises the physical VLANs
  (`192.168.1.0/24`, `192.168.42.0/24`, `192.168.69.0/24`, plus whatever
  `10.0.0.0/24` is); a cluster node advertises only `10.42.0.0/16` and
  `10.43.0.0/16`. No duplicates unless redundancy is deliberate.
- **DNS**: the UCG serves the `goyangi.io` split-horizon zone (it already
  receives Kubernetes Service/HTTPRoute records through
  `external-dns-unifi`), with upstream forwarding for everything else. Public
  resolution must stay public for non-tailnet clients and for the
  Cloudflare -> Towonel path.
- **Edge VPS as a member**: join it to Headscale so the VPS can reach home and
  home can reach VPS services over the tailnet. Do **not** advertise the VPS
  docker network by default: that would expose OpenBao, CrowdSec and Doco-CD to
  every tailnet device. Publish only named services if a use case appears.
- **Kubernetes**: the Tailscale operator is _not_ Headscale-compatible (its
  workflow assumes Tailscale's OAuth client and API). Replace it with a plain
  `tailscaled` Deployment (pre-auth key in a Secret) if the cluster must still
  be a subnet router, and drop the Tailscale `Service` type proxies.

## Phases

Each phase is independently verifiable and reversible; keep the SaaS tailnet
running throughout.

**Phase 1 — control plane (done).** Headscale + Headplane live, OIDC-only through
Pocket ID (`admin` group), embedded DERP, firewall allowlist.

**Phase 2 — DNS, before any client moves.** Headscale currently has
`dns.override_local_dns: true`, `magic_dns: true`, `base_domain:
tail.goyangi.io`, global nameservers `1.1.1.1`/`1.0.0.1` and **`split: {}`**.
Any device that joins today therefore resolves `goyangi.io` _publicly_ and loses
split-horizon answers. Set:

```yaml
dns:
    nameservers:
        global: [1.1.1.1, 1.0.0.1]
        split:
            goyangi.io: [<UCG LAN IP>]
```

Verify from a joined client that `dig goyangi.io` returns the LAN address and
that an unrelated public name still resolves. Do not remove `k8s_gateway` until
the UCG answers every record that is needed remotely, including physical hosts
like the NAS (the k8s_gateway only knew about Services and HTTPRoutes, so
`nas.goyangi.io` may need an explicit record).

**Phase 3 — the gateway.** Re-enrol the UCG with `--login-server` and give it the
physical VLAN routes, taking them from the cluster Connector. This is the
riskiest device: UniFi OS, a community installer, state under `/data/tailscale`,
and a failed switch means the LAN loses its overlay path. Read
`references/unifi-gateway-tailscale.md` first, keep a direct LAN recovery path,
and never mint an auth key by inventing one.

**Phase 4 — cluster.** Replace the operator with a plain subnet router node for
`10.42.0.0/16`, `10.43.0.0/16`. Recreate the DNS path only if the UCG cannot
serve a needed record.

**Phase 5 — end devices, one at a time.** Then the NAS (identify its supervisor
first: a re-enrol needs both the flags and, for a clean identity, its state), then
macOS, iOS/Android, tvOS. Keep each device's SaaS login as the rollback until its
Headscale path is verified.

**Phase 6 — decommission.** Only once every device is verified and the cluster
path works. Keep the SaaS account until then.

## Decisions needed

1. Split-DNS target: the UCG's LAN IP (as above), or the existing k8s_gateway
   kept as the resolver? The UCG is the cleaner single resolver, the k8s_gateway
   already works.
2. Does the Kubernetes cluster need to stay reachable from the tailnet at all
   (subnet router replacement), or can those routes be dropped?
3. Join the VPS to the tailnet, and for what — ops access to home, or exposing
   specific VPS services over the tailnet instead of the public internet?
4. Device naming: keep the Tailscale hostnames, and what `base_domain` (currently
   `tail.goyangi.io`)?
5. Exit node: keep the UCG offering exit, and does the VPS ever need to?

## Risks and gotchas

- **Every device gets a new tailnet IP** (Headscale allocates from
  `100.64.0.0/10`). Anything referencing old `100.x` addresses breaks. The
  employer-managed Mac's VPN policy may also overlap the new range.
- **Headscale pre-auth keys take a numeric user ID**, not a name:
  `headscale preauthkeys create --user 1`. A name fails with
  `strconv.ParseUint: parsing "<name>": invalid syntax` on stderr and yields an
  empty key, which silently falls back to interactive login.
- **Only the Pocket ID `admin` group can complete the OIDC web login** (the
  `headscale` client is restricted to it; the group holds `ac` only). Logging in
  as `hawow`, `ph` or `sophie-he` will fail the registration flow.
- **Client version compatibility is unproven for 1.106.6** (the gateway). The
  enrolled test client was 1.104.7. Verify against the gateway's version before
  switching the router.
- **Our DERP is a single point of failure** by design (`derp.urls: []`). It is
  3.5 ms away and fine in normal operation, but if the VPS is down, relay stops
  for the whole tailnet. Headscale's embedded DERP also has no throughput
  optimisation.
- **Post-quantum is unavailable**: Tailscale 1.106's hybrid ML-KEM-768 needs
  control-plane support Headscale has not implemented. A PQ-mandatory workload
  must not depend on this tailnet.
- **Tailscale ACLs, tags, device approvals and DNS settings do not transfer**;
  Headscale policy v2 and route approvals must be written from scratch.
- **The gateway's node identity lives in `/data/tailscale`**; resetting it
  discards the identity and needs the recovery path documented in the skill.
