# Headscale + Headplane

Doco-CD discovers this stack as `07-headscale`. Caddy terminates TLS for `headscale.goyangi.io`, serves Headscale at `/` and routes `/admin` to Headplane. Headplane's base path must be explicitly `/admin`. Keep Cloudflare proxying disabled for this hostname: Headscale requires WebSocket upgrades. UDP 3478 is currently not published because embedded DERP/STUN is disabled; enable and validate the direct UDP path before claiming forced relay is available. Tailscale's DERP map remains configured as fallback.

## Initial deployment gate

The stack does not yet have verified end-to-end credential delivery. The two Pocket ID client CRs each create an operator-owned, write-only client secret. Doco-CD is configured to resolve `HEADSCALE_OIDC_CLIENT_SECRET` from a separate 1Password field, but the field must contain the same value as the operator-generated `headscale-oidc` Secret. No matching-field existence or equality has been proven. Do not launch Headscale until equality is verified without displaying either value. This is a known two-sided custody handoff, not an automatically completed secret link.

`HEADPLANE_COOKIE_SECRET` is also a required Doco-CD field and is not proven to exist. It must be exactly 32 characters. Doco-CD resolves all mappings globally; any missing field can block deployment of unrelated edge stacks. Verify both fields and their lengths before triggering a poll or merge-driven deployment.

Headscale starts first, with Headplane held back. Then:

1. Materialise `HEADPLANE_COOKIE_SECRET` and the operator-generated Headscale client secret into root-owned files under `/opt/headscale/secrets` with mode `0600`. Never log or print their contents.
2. Run the pinned Headscale image's `headscale configtest` against the committed config. Confirm its startup and OIDC discovery reach `https://id.goyangi.io`.
3. Start Headscale only and verify its health/control API.
4. Generate an API key through the Headscale Unix socket. Capture it directly into `/opt/headscale/secrets/headscale-api-key` with restrictive permissions; never put it in shell history, logs or output.
5. Start Headplane and verify `/admin` and its API connection. Do not expose the API key through Doco-CD's global secret resolver.

The read-only Headplane config and socket mounts intentionally disable config editing and Docker integration. Headplane's UI OIDC is disabled for now because identity-linking semantics have not been approved.

## Host paths and rollback

The tagged Ansible `data-dirs` task creates `/opt/headscale/{config,data,run,headplane,secrets}` with restrictive modes for state and secrets. Do not run the full edge playbook: it can overwrite Doco-CD credential files when required environment values are absent. Do not delete Headscale database, key or session paths during rollback.

NetBird was removed; this change does not recreate it. Tailscale clients, routes, DNS and UniFi configuration are untouched. Do not change or migrate any VPN client until a separate acceptance gate passes.

## Validation still required

Image tags and digests were checked against registry manifests, and local YAML parsing, Pocket ID kustomization rendering and Renovate config validation passed. Not yet validated: exact Compose behavior on the VPS Compose version, `headscale configtest` on the pinned image, installed Pocket ID CRD schema and live reconciliation, Caddy adaptation on the deployed image, the public unproxied DNS result, UDP firewall reachability and the two 1Password field prerequisites. The Compose image pull CI check skipped the pull stage, so registry presence is not runtime startup proof.

Merge is not deployment. Before claiming success, verify the deployed Doco-CD revision and actual Compose file, then check Headscale/Headplane health, DNS, control API, UI login and client flow. Docs: [Headscale reverse proxy](https://headscale.net/stable/ref/integration/reverse-proxy/), [Headscale OIDC](https://headscale.net/stable/ref/oidc/), [Headscale DERP](https://headscale.net/stable/ref/derp/), [Headplane Docker](https://headplane.net/install/docker), [Headplane configuration](https://headplane.net/configuration/).
