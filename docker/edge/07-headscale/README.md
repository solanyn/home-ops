# Headscale + Headplane

Doco-CD discovers this stack as `07-headscale`. Caddy terminates TLS for `headscale.goyangi.io` (Headscale control/API at `/`) and `headplane.goyangi.io` (Headplane UI). Keep Cloudflare proxying disabled for both hostnames: Headscale requires WebSocket upgrades. UDP 3478 is published on the host for embedded DERP/STUN. Tailscale's DERP map remains configured as fallback.

Headplane mounts `/opt/headscale/config` writable so its configuration editor can save Headscale config; the Headscale container itself keeps that path read-only. Headplane also mounts the Docker socket read-only and `integration.docker` targets `container_name: headscale`: Headscale reads its config only at startup, so saving an edit in the UI needs a restart, and the socket is how Headplane performs it. The socket is root-equivalent on the host and Headplane's own login is the only gate in front of it; keep the UI behind OIDC before exposing it more widely. `/var/lib/headplane` is a named volume (`headplane-data`) because Headplane keeps its own SQLite database there: `users` (OIDC subject to Headscale user mapping, roles and capabilities), `auth_sessions` (session and API-key hashes) and `host_info` cache. Losing that volume means re-onboarding users and losing sessions even though node data still lives in Headscale.

`dns.extra_records_path` points at `/etc/headscale/extra_records.json`, which Headplane writes through its writable config mount while Headscale only reads it. With it set, DNS records edited in Headplane apply without a restart. Seed that file (a JSON array, `[]` is fine) on the host before the stack starts. Headscale rejects `dns.extra_records` and `dns.extra_records_path` in the same config and exits with a fatal config error, so the inline `extra_records` list must not be present.

Two config sources differ and both matter. Compose comes from the Doco-CD artifact checkout, so `./config/headplane.yaml` is the committed file and a push updates it. Headscale's config and Headplane's view of it are the **host** path `/opt/headscale/config`, which Doco-CD does not write: seed `config.yaml` there from the committed copy when it changes, then restart Headscale. The host path is deliberate, because a configuration edit saved in the Headplane UI must survive the next deploy, which it would not if it were bind-mounted from the per-revision artifact directory.

The Compose service config uses `HEADPLANE_CONFIG_PATH`; OIDC and cookie secrets are now mounted from `/opt/headscale/secrets` at `/run/secrets` and referenced by the reviewed application config. The corresponding Doco-CD external-secret mappings have been removed, so missing 1Password fields for those two names are not Doco-CD deployment prerequisites.

Preserve the intended route design: `headscale.goyangi.io` serves Headscale and `headplane.goyangi.io` serves the Headplane UI, each with TLS termination, WebSocket support and Cloudflare proxying disabled. Do not enable Headplane UI OIDC or enrol/cut over clients as part of bootstrap.

Headplane can edit the Headscale config file, but Headscale only reads it at startup, so applying an edit requires restarting the Headscale container. No restart integration is enabled: the Docker, proc and Kubernetes integrations are all off, so a config change edited in the UI is saved but not applied until Headscale is restarted out of band. Adding the Docker integration would mean mounting the Docker socket into Headplane, which grants effective root on the VPS; do not enable it without an explicitly reviewed, narrowly scoped socket proxy.

## Staged bootstrap

1. Provision only Headscale host paths with the reviewed `headscale-dirs` selection; broad `data-dirs` is not used. Never run the full edge playbook for this preparation because it can rewrite Doco-CD credentials from environment lookups.
2. Before any secret write, explicitly read/verify the OpenBao item through the trusted Mac bridge using the non-secret-safe procedure; absence of a secret file on the VPS is not proof the OpenBao value exists. Do not run the current `bootstrap-secrets.py`: it requires the OpenBao read to succeed and overwrites OpenBao values as part of its flow, even when values already exist. It also uses a root token and contains no narrow role/policy boundary. The separate `bootstrap-headscale.sh` is not a safe alternative: it invokes that helper, does not `set -o pipefail` for the Kubernetes-secret pipeline, and attempts only the same secrets-directory creation. Treat both scripts as unapproved/unverified until independently corrected and reviewed; do not execute them.
3. Once the gates above are resolved, transfer the Pocket ID-generated OIDC secret and persistent cookie secret from trusted `mac.internal` to `/opt/headscale/secrets/headscale-oidc` and `headplane-cookie`. Keep files root-owned mode `0600`, verify metadata only and confirm the pinned container identities can read them. Never print or log values.
4. Validate Headscale config with the pinned image's `headscale configtest` and verify OIDC discovery to `https://id.goyangi.io`.
5. Start Headscale alone after explicit approval; verify health/control API and OIDC initiation.
6. Only after Headscale is healthy, create an API key via the Headscale Unix socket. Store it at OpenBao `kv/headscale` field `HEADSCALE_API_KEY`, then transfer it to `/opt/headscale/secrets/headscale-api-key` with root ownership and mode `0600`.
7. Start Headplane only after explicit approval; verify `/admin`, API connection and login/session persistence.

No Doco-CD global poll, service start, client cutover or route change has happened as part of preparation. Docker Compose CLI validation, live operator schema/reconciliation, live configtest, runtime file readability, Caddy adaptation, public DNS and UDP reachability remain separate checks.

## Host paths and rollback

The required bind mounts are `/opt/headscale/config`, `/opt/headscale/data`, `/opt/headscale/run`, `/opt/headscale/headplane` and `/opt/headscale/secrets`. Use only the reviewed `headscale-dirs` Ansible selection to create them; do not use broad `data-dirs`. Do not delete Headscale database, key or session paths during rollback.

NetBird was removed; this change does not recreate it. Tailscale clients, routes, DNS and UniFi configuration are untouched. Do not change or migrate any VPN client until a separate acceptance gate passes.

## Validation still required

Image tags and digests were checked against registry manifests, and local YAML parsing, Pocket ID kustomization rendering and Renovate config validation passed. Not yet validated: exact Compose behavior on the VPS Compose version, `headscale configtest` on the pinned image, installed Pocket ID CRD schema and live reconciliation, Caddy adaptation on the deployed image, the public unproxied DNS result and UDP firewall reachability. The old 1Password field prerequisites are no longer deployment gates because the mappings were removed; file delivery and metadata-only readability on the VPS are the remaining secret-delivery checks. The Compose image pull CI check skipped the pull stage, so registry presence is not runtime startup proof.

Merge is not deployment. Before claiming success, verify the deployed Doco-CD revision and actual Compose file, then check Headscale/Headplane health, DNS, control API, UI login and client flow. Docs: [Headscale reverse proxy](https://headscale.net/stable/ref/integration/reverse-proxy/), [Headscale OIDC](https://headscale.net/stable/ref/oidc/), [Headscale DERP](https://headscale.net/stable/ref/derp/), [Headplane Docker](https://headplane.net/install/docker), [Headplane configuration](https://headplane.net/configuration/).
