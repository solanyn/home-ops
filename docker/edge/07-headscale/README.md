# Headscale + Headplane

Doco-CD discovers this stack as `07-headscale` alongside the existing edge services. Caddy terminates TLS on `headscale.goyangi.io`, proxies all Headscale control traffic to port 8080 and routes the `/admin` UI path to Headplane. Headscale needs UDP 3478 reachable publicly for embedded DERP/STUN. The DNS name must be unproxied by Cloudflare: Headscale's Tailscale-control WebSocket protocol requires WebSocket POST upgrades, which Cloudflare's proxy does not support.

## Secrets and first start

- The cookie secret must be 32 random characters and be available as `HEADPLANE_COOKIE_SECRET` in the Doco-CD environment before Headplane starts. Doco-CD resolves all mappings globally, so do not commit a mapping to a field that does not yet exist.
- A local provisioning helper writes the cookie secret to `/opt/headscale/secrets/headplane-cookie` mode `0600`. It reads only environment variables and prints no secret values.
- Headplane starts in API-key login mode. Start Headscale first, generate a long-lived API key with `headscale apikeys create` via its CLI socket, and sign in at `/admin`. OIDC is a later, optional step with separate Pocket ID client configuration; the user's recent note about OIDC identity merging should be considered before enabling it.
- Headplane's Docker integration and config editing are intentionally disabled. No Docker socket is mounted; read-only config/state access is provided. Network/DNS edits need deliberate handling outside the UI until a socket proxy is threat-modelled.

## Persistent data and rollback

Ansible `data-dirs` prepares `/opt/headscale/{config,data,run,headplane,secrets}`. Headscale's SQLite database, node keys and Headplane session data persist there. Do not remove these paths during rollback; they contain new identity and key material.

This stack addition does not delete Tailscale or edit its clients, routes, DNS, or UniFi configuration. NetBird was removed at Andrew's direction and will not be recreated. Test a phone client, direct connectivity and forced relay before considering any further VPN changes.

## Validation/deploy gate

Headscale 0.29.8 and Headplane 0.8.3 image tags and digests were checked against their registries on 2026-12-22. Their exact configs still need validation against those release images and the VPS Compose version. Render Caddy with the live Caddy image and confirm the WebSocket protocol, public DNS proxy status and UDP 3478 firewall reachability. Pocket ID CRs are separate clients; validate them against the installed CRD schema. Doco-CD must not receive references to secrets that do not yet exist.

A merge is not a deploy. After merge, check the new Doco-CD deployment's source revision and actual Compose file, then validate container health, API, UI and DNS. Do not manually start or stop the stack as part of PR preparation.

References: [Headscale reverse proxy](https://headscale.net/stable/ref/integration/reverse-proxy/), [Headscale OIDC](https://headscale.net/stable/ref/oidc/), [Headscale DERP](https://headscale.net/stable/ref/derp/), [Headplane Docker install](https://headplane.net/install/docker), [Headplane SSO](https://headplane.net/features/sso).
