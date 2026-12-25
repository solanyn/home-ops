# Headscale + Headplane

Doco-CD discovers this stack as `07-headscale`. Caddy terminates TLS for `headscale.goyangi.io` (Headscale control/API at `/`) and `headplane.goyangi.io` (Headplane UI). Keep Cloudflare proxying disabled for both hostnames: Headscale requires WebSocket upgrades.

The embedded DERP server is enabled (`derp.server.enabled: true`, region `999` / code `headscale`,
advertising the VPS's own IPv4, `verify_clients: true` so only tailnet nodes may relay). Relayed
traffic therefore goes through this box: `derp.urls` is empty, which drops Tailscale's free DERP
map. That makes this server a single point of failure for relay — restore
`urls: [https://controlplane.tailscale.com/derpmap/default]` to get the fallback back. UDP 3478 is
published on the host for STUN (`3478/udp` is in the host firewall allowlist — see
`docker/edge/README.md`) and `/derp` is served over the same TLS endpoint as the control plane, so
Caddy needs no extra route.

Check it from a registered node with `tailscale debug derp headscale` (the region code) or
`tailscale debug derp-map`. Clients reach the relay at `https://headscale.goyangi.io/derp`.

## Headplane integration

Headplane mounts `/opt/headscale/config` writable so its configuration editor can save Headscale config; the Headscale container itself keeps that path read-only. Headplane also mounts the Docker socket read-only and `integration.docker` targets `container_name: headscale`: Headscale reads its config only at startup, so saving an edit in the UI needs a restart, and the socket is how Headplane performs it. The socket is root-equivalent on the host and Headplane sign-in is the only gate in front of it, so keep UI OIDC enabled and the Pocket ID client restricted to the admin group.

`/var/lib/headplane` is a named volume (`headplane-data`) because Headplane keeps its own SQLite database there: `users` (OIDC subject to Headscale user mapping, roles and capabilities), `auth_sessions` (session and API-key hashes) and `host_info` cache. Losing that volume means re-onboarding users and losing sessions even though node data still lives in Headscale.

`dns.extra_records_path` points at `/etc/headscale/extra_records.json`, which Headplane writes through its writable config mount while Headscale only reads it. With it set, DNS records edited in Headplane apply without a restart. `bootstrap-secrets.py` seeds that file (a JSON array, `[]` initially) on a host where it is absent. Headscale rejects `dns.extra_records` and `dns.extra_records_path` in the same config and exits with a fatal config error, so the inline `extra_records` list must not be present.

## DNS

Headscale sends clients `tail.goyangi.io` as MagicDNS plus a split route for
`goyangi.io` to the `dns` node's IPv6 ingress `fd7a:115c:a1e0:69::4` (the
Kubernetes `tailscale-dns` proxy in front of k8s-gateway). Cluster addresses
win; non-cluster `goyangi.io` names fall through to public resolvers.

Verified from a client: MagicDNS returned `edge-vps.tail.goyangi.io -> 100.69.0.5`,
the split resolver returned `grimmory.goyangi.io -> 192.168.69.126`, and
`headscale.goyangi.io` fell through to `139.99.135.40` over both UDP and TCP.

## Authentication

Headplane signs users in through Pocket ID, and that is the only way in: `oidc.disable_api_key_login` is set, so `/admin/login` redirects straight to `/admin/oidc/start` and no API-key form is served. The `headplane` OIDC client exists in the operator CRDs with the callback `https://headplane.goyangi.io/admin/oidc/callback`, restricted to the `admin` group, so only group members can sign in — currently just `ac`. PKCE stays off because the client has `pkceEnabled: false`; set both if that changes. The client secret is delivered as the file `/opt/headscale/secrets/headplane-oidc` (root-owned `0600`) and read through `oidc.client_secret_path`. `default_role: admin` covers members admitted by the group gate until a role claim exists.

`oidc.issuer` must match Pocket ID's discovery `issuer` exactly — `https://id.goyangi.io`, with no
trailing slash. A trailing slash makes every callback fail with
`invalid_id_token: JWT claim validation failed: iss`, and because API-key login is disabled that
failure presents as an endless `/admin/login` → `/admin/oidc/start` → IdP → `/admin/oidc/callback`
redirect loop rather than a single error page. The first OIDC user to sign in becomes Headplane's owner.

Headplane still needs the Headscale API key from `api_key_path` to talk to Headscale; disabling API-key login removes that key as a sign-in credential, not as Headplane's upstream credential. To recover from a broken IdP, unset `disable_api_key_login`, redeploy and sign in with the key.

## Config sources

Three config paths differ and all of them matter.

- `./config/headplane.yaml` comes from the Doco-CD artifact checkout, so a push updates it directly.
- `./config/config.yaml`, `./config/extra_records.json` and `./config/policy.hujson` are committed, but the containers read them
  from the **host** path `/opt/headscale/config`, which Doco-CD never writes. On a rebuilt host,
  `bootstrap-secrets.py` copies them into place from the revision Doco-CD actually published: without
  that step Headscale starts with no config and crash-loops. Restart Headscale after `config.yaml`
  changes.
- The host path is deliberate, because a configuration edit saved in the Headplane UI must survive the
  next deploy, which it would not if it were bind-mounted from the per-revision artifact directory.

Because Headplane may legitimately rewrite both host files, they are seeded **only when absent** and an
existing file that differs from the artifact is reported as `drift` rather than overwritten. `--force`
overwrites; `--check` never writes.

The Compose service config uses `HEADPLANE_CONFIG_PATH`; the OIDC and cookie secrets are mounted from `/opt/headscale/secrets` at `/run/secrets` and referenced by the application config. The corresponding Doco-CD external-secret mappings have been removed, so missing 1Password fields for those names are not Doco-CD deployment prerequisites.

## Host paths and rollback

The required bind mounts are `/opt/headscale/config`, `/opt/headscale/data`, `/opt/headscale/run`, `/opt/headscale/secrets` and `/opt/headscale/backup/logs`, plus the `headplane-data` volume. `/opt/headscale/data` holds the tailnet's identities and is backed up (below): losing it means re-registering every node under a new server identity. Use only the reviewed `headscale-dirs` Ansible selection to create host paths; do not use broad `data-dirs`, and never run the full edge playbook for this preparation because it can rewrite Doco-CD credentials from environment lookups. Do not delete Headscale database, key or session paths during rollback.

Keep `/opt/headscale/docker-compose.yaml` absent. Doco-CD runs the stack from its own artifact checkout, so a copy on the host risks duplicate containers if it is ever run by hand.

## Host secret provisioning

`scripts/bootstrap-secrets.py` (entry point: `scripts/bootstrap-headscale.sh`) provisions the host in
two halves and needs kubectl plus the edge SSH key only — no OpenBao token and no 1Password read.

Secret files, from cluster Secrets:

| host file                                 | cluster source                                  |
| ----------------------------------------- | ----------------------------------------------- |
| `/opt/headscale/secrets/headscale-oidc`   | `default/headscale-oidc`, key `client-secret`   |
| `/opt/headscale/secrets/headplane-oidc`   | `default/headplane-oidc`, key `client-secret`   |
| `/opt/headscale/secrets/headplane-cookie` | `default/headplane-cookie`, key `cookie-secret` |

The two client secrets are owned by the Pocket ID operator; the cookie is materialised from OpenBao
by the ExternalSecret in `kubernetes/apps/default/headscale`. The script is idempotent, validates the
shape of every value before installing it, streams values over ssh on stdin, and reports only lengths
and sha256 prefixes. `--check` compares without writing. The Headscale API key is reported but never
rewritten: Headscale generates it, it lives in the Headscale database, and its lifecycle is in
`docs/headplane-headscale-key-procedure.md`.

Then the repo-managed config files, copied inside the VPS from the published artifact:

| host file                                  | artifact source                                      |
| ------------------------------------------ | ---------------------------------------------------- |
| `/opt/headscale/config/config.yaml`        | `docker/edge/07-headscale/config/config.yaml`        |
| `/opt/headscale/config/extra_records.json` | `docker/edge/07-headscale/config/extra_records.json` |
| `/opt/headscale/config/policy.hujson`      | `docker/edge/07-headscale/config/policy.hujson`      |

Run it from the trusted workstation bridge (`mac.internal`), which is the only place the edge SSH key
exists. After a rotation, re-run it and restart the containers: Headscale and Headplane read these
files only at startup. On a fresh host run it after Doco-CD has deployed once (which publishes the
artifact it copies from), then restart Doco-CD so the stack picks up the seeded config.

Do not hand-install these files with `kubectl get secret -o jsonpath='{.data.client-secret}'` output.
That field is base64, and writing it verbatim to the file makes Headscale present the base64 text as
its `client_secret`, which Pocket ID rejects as `invalid_client` at the first enrolment attempt. The
failure is silent until a login is tried, because Headscale only reads the secret during the token
exchange.

## Client identity and restore

Operator proxies keep their tailnet identity in Kubernetes state Secrets
(`ts-<resource>-<suffix>-0`, mounted as `tailscaledconfig-0`). A Headscale
restart is non-destructive: the six node IDs and IP assignments survived the
restart used to apply the DNS config. Do not delete or rename the Connector or
the `tailscale-dns` Service to force re-authentication; that changes the parent
UID and generates new state Secrets and nodes.

Restoring `/opt/headscale/data` from the B2 backup preserves `db.sqlite` (node
IDs, IP allocations, routes, policy, OAuth clients and API keys) plus the
server's Noise/DERP keys, so operator and manual clients reconnect as the same
nodes. A fresh database loses all of that; Headscale 0.30 offers no API to pin a
replacement node to an old IP, so restore the backup rather than re-enrolling
when IP stability matters.

## Backups

`headscale-backup` is a Doco-CD `one_off` job (03:37 daily, staggered after the OpenBao job) that
captures the three things Headscale cannot regenerate — `db.sqlite` (users, nodes, routes, policy),
`noise_private.key` (the control-plane identity) and `derp_server_private.key` — as an
age-encrypted tarball in `goyangi-edge/headscale`.

- The database is captured with SQLite's online backup API opened read-only, so the archive is
  consistent while Headscale keeps running and no journal is created beside the live database. The
  copy is checked with `PRAGMA integrity_check` and the archive members are listed back before upload.
- It reuses the existing read-only `openbao-backup` AppRole purely to fetch the B2 upload key. That
  role can only read `sys/storage/raft/snapshot` and `kv/data/backblaze` — no write, delete or restore
  — so this job introduces no new credential and no write path into OpenBao.
- The job never restores, and it is not a disaster-recovery automation. Restore is manual and offline:
  fetch the object, decrypt with `age -d` and the private key, stop Headscale, put `db.sqlite` and the
  key files back in `/opt/headscale/data`, start Headscale.
- Retention is whatever the bucket lifecycle rule applies to the `headscale/` prefix. That rule has to
  be added in B2 separately; the existing rule covers only `openbao/`.
- `headplane-data` (the UI's own volume: users, sessions) is not covered. Losing it means re-onboarding
  UI users through OIDC, not losing the tailnet or its nodes.

NetBird was removed; this change does not recreate it. Tailscale clients, routes, DNS and UniFi configuration are untouched. Do not change or migrate any VPN client until a separate acceptance gate passes.

## Verified on the deployed stack

- Headscale `0.29.8` and Headplane `0.8.3` run under Doco-CD; `headscale configtest` passes.
- `https://headscale.goyangi.io/` returns 200 and `https://headplane.goyangi.io/` redirects to `/admin/login`, which returns 200.
- Headplane logs `Connected to Headscale 0.29.8`, finds the Headscale config and the extra-records file, and attaches to `/headscale` through the Docker integration.
- `/admin/oidc/start` redirects to `https://id.goyangi.io/authorize` with `client_id=headplane` and the registered callback URL.
- `/admin/login` redirects to `/admin/oidc/start` and serves no API-key field, so Pocket ID is the only way in.
- `headscale-oidc` and `headplane-oidc` on the host are byte-identical to the operator's Secrets, and
  `bootstrap-secrets.py --check` reports 0 files changed.
- Seeding is verified in all six states against a throwaway artifact tree: absent → seeded, matching →
  `same`, differing → `drift` with the host file left untouched, `--check` → never writes, `--force` →
  `overwrote`, and no published artifact → `no-artifact` with no write.
- The backup job was run by hand (`docker compose run --rm headscale-backup`) and uploaded a verified
  object; see the log at `/opt/headscale/backup/logs/backup.log`.

## Rotating a client secret

Both clients set `clientSecretOverlap: "15m"`, so a rotation keeps the superseded secret valid in
Pocket ID long enough to update the host:

1. `kubectl annotate pocketidoidcclient <headscale|headplane> -n default pocketid.internal/regenerate-client-secret='true'`
   (or let `spec.clientSecretRotation` do it on a schedule). The annotation is removed by the operator.
2. Wait for `status.lastRotatedAt` to move.
3. `scripts/bootstrap-secrets.py` from the workstation bridge, then restart the consumer:
   `docker restart headscale` / `docker restart headplane`.

Without the overlap the old secret is deleted the moment the new one is stored, so the copy on the
host goes stale immediately and every login fails until it is replaced.

Image tags are digests pulled by Doco-CD, not by the repository's pull check. Client enrolment, control-plane behaviour and a completed OIDC login still need a real device and a real Pocket ID user. Docs: [Headscale reverse proxy](https://headscale.net/stable/ref/integration/reverse-proxy/), [Headscale OIDC](https://headscale.net/stable/ref/oidc/), [Headscale DERP](https://headscale.net/stable/ref/derp/), [Headplane Docker](https://headplane.net/install/docker), [Headplane configuration](https://headplane.net/configuration/).
