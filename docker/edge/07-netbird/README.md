# NetBird self-hosted (edge VPS)

Pilot deployment, side by side with Tailscale. Not a cutover: no Tailscale
component is removed by this stack.

## Shape

- `netbird-server` -- combined Management + Signal + Relay + STUN process
  (v0.85.2). Embedded STUN publishes UDP 3478; everything else is reached
  through Caddy over the shared `edge` network, so nothing binds 80/443 here.
- `netbird-dashboard` -- the web console, proxied by Caddy at
  `netbird.goyangi.io` with the API/gRPC paths routed to `netbird-server`.
- Reliability comes from the relay and STUN being in-process: peers that cannot
  connect directly still get a relayed path without a separate Coturn container.

## Required host preparation

`/opt/netbird/data` is declared in `ansible/edge/playbook.yaml` alongside the
other edge data directories, so it is created by the playbook rather than by a
manual step. The image declares no `User`, so the process runs as **root** and
creates its own files there; no ownership juggling is needed. Running it as a
non-root uid would be better, but that has to be tested against a live start
(the server writes its store and generated keys under the data dir) rather than
assumed, so it is left as a follow-up instead of guessed at here.
`no-new-privileges` is already set.

## Secrets

Three values must exist in 1Password before this stack is merged, because
Doco-CD resolves every `external_secrets` entry before deploying any stack:

| 1Password field                    | Purpose                      | Suggested generation   |
| ---------------------------------- | ---------------------------- | ---------------------- |
| `NETBIRD_RELAY_AUTH_SECRET`        | relay credential signing     | `openssl rand -hex 32` |
| `NETBIRD_SESSION_COOKIE_KEY`       | embedded IdP session cookies | `openssl rand -hex 16` |
| `NETBIRD_DATASTORE_ENCRYPTION_KEY` | SQLite field encryption      | `openssl rand -hex 32` |

`NETBIRD_SESSION_COOKIE_KEY` must be 16, 24 or 32 bytes; `openssl rand -hex 16`
yields 32 hex characters, which is 32 raw bytes and therefore valid.

## Post-deploy: Pocket ID login

1. The `PocketIDOIDCClient` in
   `kubernetes/apps/default/pocket-id-operator/resources/oidc-netbird.yaml`
   registers the client; read the generated secret from the `netbird-oidc`
   Kubernetes Secret.
2. In the NetBird dashboard: Settings -> Identity Providers -> Add -> PocketID,
   with issuer `https://id.goyangi.io` (no trailing slash) plus the client ID
   and secret.
3. NetBird prints its redirect URL. Confirm it matches the `callbackUrls` in the
   CR and remove any entry that does not.

## Verification

- `https://netbird.goyangi.io/oauth2/.well-known/openid-configuration` returns
  JSON -- this is the readiness probe upstream's installer uses.
- `netbird.goyangi.io` serves the dashboard and `/api/` reaches management.
- UDP 3478 answers from outside the host.
- TLS negotiates `X25519MLKEM768` (Caddy 2.10+ does this by default), which the
  post-quantum requirement depends on.
