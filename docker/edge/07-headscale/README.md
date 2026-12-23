# Headscale + Headplane

Doco-CD discovers this stack as `07-headscale`. Caddy terminates TLS for `headscale.goyangi.io` (Headscale control/API at `/`) and `headplane.goyangi.io` (Headplane UI). Keep Cloudflare proxying disabled for both hostnames: Headscale requires WebSocket upgrades. UDP 3478 is published on the host for embedded DERP/STUN. Tailscale's DERP map remains configured as fallback.

## Headplane integration

Headplane mounts `/opt/headscale/config` writable so its configuration editor can save Headscale config; the Headscale container itself keeps that path read-only. Headplane also mounts the Docker socket read-only and `integration.docker` targets `container_name: headscale`: Headscale reads its config only at startup, so saving an edit in the UI needs a restart, and the socket is how Headplane performs it. The socket is root-equivalent on the host and Headplane sign-in is the only gate in front of it, so keep UI OIDC enabled and the Pocket ID client restricted to the admin group.

`/var/lib/headplane` is a named volume (`headplane-data`) because Headplane keeps its own SQLite database there: `users` (OIDC subject to Headscale user mapping, roles and capabilities), `auth_sessions` (session and API-key hashes) and `host_info` cache. Losing that volume means re-onboarding users and losing sessions even though node data still lives in Headscale.

`dns.extra_records_path` points at `/etc/headscale/extra_records.json`, which Headplane writes through its writable config mount while Headscale only reads it. With it set, DNS records edited in Headplane apply without a restart. Seed that file (a JSON array, `[]` is fine) on the host before the stack starts. Headscale rejects `dns.extra_records` and `dns.extra_records_path` in the same config and exits with a fatal config error, so the inline `extra_records` list must not be present.

## Authentication

Headplane signs users in through Pocket ID, and that is the only way in: `oidc.disable_api_key_login` is set, so `/admin/login` redirects straight to `/admin/oidc/start` and no API-key form is served. The `headplane` OIDC client exists in the operator CRDs with the callback `https://headplane.goyangi.io/admin/oidc/callback`, restricted to the `admin` group, so only group members can sign in — currently just `ac`. PKCE stays off because the client has `pkceEnabled: false`; set both if that changes. The client secret is delivered as the file `/opt/headscale/secrets/headplane-oidc` (root-owned `0600`) and read through `oidc.client_secret_path`. `default_role: admin` covers members admitted by the group gate until a role claim exists. The first OIDC user to sign in becomes Headplane's owner.

Headplane still needs the Headscale API key from `api_key_path` to talk to Headscale; disabling API-key login removes that key as a sign-in credential, not as Headplane's upstream credential. To recover from a broken IdP, unset `disable_api_key_login`, redeploy and sign in with the key.

## Config sources

Two config sources differ and both matter. Compose comes from the Doco-CD artifact checkout, so `./config/headplane.yaml` is the committed file and a push updates it. Headscale's config and Headplane's view of it are the **host** path `/opt/headscale/config`, which Doco-CD does not write: seed `config.yaml` there from the committed copy when it changes, then restart Headscale. The host path is deliberate, because a configuration edit saved in the Headplane UI must survive the next deploy, which it would not if it were bind-mounted from the per-revision artifact directory.

The Compose service config uses `HEADPLANE_CONFIG_PATH`; the OIDC and cookie secrets are mounted from `/opt/headscale/secrets` at `/run/secrets` and referenced by the application config. The corresponding Doco-CD external-secret mappings have been removed, so missing 1Password fields for those names are not Doco-CD deployment prerequisites.

## Host paths and rollback

The required bind mounts are `/opt/headscale/config`, `/opt/headscale/data`, `/opt/headscale/run` and `/opt/headscale/secrets`, plus the `headplane-data` volume. Use only the reviewed `headscale-dirs` Ansible selection to create host paths; do not use broad `data-dirs`, and never run the full edge playbook for this preparation because it can rewrite Doco-CD credentials from environment lookups. Do not delete Headscale database, key or session paths during rollback.

Keep `/opt/headscale/docker-compose.yaml` absent. Doco-CD runs the stack from its own artifact checkout, so a copy on the host risks duplicate containers if it is ever run by hand.

Never execute `scripts/bootstrap-secrets.py` or `scripts/bootstrap-headscale.sh`. The helper requires the OpenBao read to succeed, uses a root token, overwrites OpenBao values as part of its flow and has no narrow role or policy boundary; the wrapper invokes it and omits `pipefail`. Both are unapproved until independently corrected and reviewed.

NetBird was removed; this change does not recreate it. Tailscale clients, routes, DNS and UniFi configuration are untouched. Do not change or migrate any VPN client until a separate acceptance gate passes.

## Verified on the deployed stack

- Headscale `0.29.8` and Headplane `0.8.3` run under Doco-CD; `headscale configtest` passes.
- `https://headscale.goyangi.io/` returns 200 and `https://headplane.goyangi.io/` redirects to `/admin/login`, which returns 200.
- Headplane logs `Connected to Headscale 0.29.8`, finds the Headscale config and the extra-records file, and attaches to `/headscale` through the Docker integration.
- `/admin/oidc/start` redirects to `https://id.goyangi.io/authorize` with `client_id=headplane` and the registered callback URL.

Image tags are digests pulled by Doco-CD, not by the repository's pull check. Client enrolment, control-plane behaviour and a completed OIDC login still need a real device and a real Pocket ID user. Docs: [Headscale reverse proxy](https://headscale.net/stable/ref/integration/reverse-proxy/), [Headscale OIDC](https://headscale.net/stable/ref/oidc/), [Headscale DERP](https://headscale.net/stable/ref/derp/), [Headplane Docker](https://headplane.net/install/docker), [Headplane configuration](https://headplane.net/configuration/).
