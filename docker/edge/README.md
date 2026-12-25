# Edge VPS (OVH)

Public edge host for towonel tunnelling, Envoy ingress, crowdsec and gatus monitoring.

## Provisioning (clickops — no Terraform)

1. Order a **VPS-1 2027** (`vps-2027-model1`) at https://www.ovhcloud.com/en-au/vps/
    - Datacenter: **SYD**
    - OS: **Ubuntu 24.04 LTS** (x64)
2. Attach the **Personal SSH Key** (1Password `kubernetes/Personal SSH Key`, ed25519) at order time.
3. Keep exactly one VPS subscription. If duplicate paid orders exist (e.g. from the abandoned Terraform flow), open a support ticket to cancel/refund the extras.

DNS is managed as IaC via the `towonel-edge` DNSEndpoint in `kubernetes/apps/network/towonel-operator/` (external-dns writes unproxied A records to Cloudflare): `towonel.goyangi.io`, `edge-doco-cd.goyangi.io`, `edge-gatus.goyangi.io` → VPS IP.

## 1Password items

| Item             | Field                     | Value                                     |
| ---------------- | ------------------------- | ----------------------------------------- |
| `towonel` (new)  | `TOWONEL_INVITE_HASH_KEY` | `openssl rand -base64 32`                 |
| `gatus` (exists) | `GATUS_HEARTBEAT_TOKEN`   | `openssl rand -base64 32`                 |
| `gatus` (exists) | `GATUS_PUSHOVER_TOKEN`    | Pushover application token (pushover.net) |

Public values (`TOWONEL_PUBLIC_URL`, `CADDY_ACME_EMAIL`) are hardcoded in the compose files, not stored in 1Password.

Create a 1Password service account scoped to read the `kubernetes` vault. Its token, plus the API keys file and webhook secret, become `/opt/doco-cd/{1pw_token,api_keys.yaml,webhook_secret}`. doco-cd 0.134.0 removed `API_SECRET`/`API_SECRET_FILE`, so the API key lives in a YAML list (`- key: <value>` with `role: full`) mounted as `/run/secrets/api_keys`.

Reuse the existing shared service account token from the `1password` item (`op://kubernetes/1password/OP_SERVICE_ACCOUNT_TOKEN`) — it already has read access to the `kubernetes` vault and is used by hermes and the GitHub Actions workflows.

## Bootstrap

```bash
# 1. Run the bootstrap playbook (installs Docker + writes doco-cd secrets)
export OP_EDGE_SERVICE_ACCOUNT_TOKEN="$(op read "op://kubernetes/1password/OP_SERVICE_ACCOUNT_TOKEN")"
export DOCO_CD_API_KEY="$(openssl rand -base64 32)"
export DOCO_CD_WEBHOOK_SECRET="$(openssl rand -base64 32)"
ansible-playbook -i ansible/edge/hosts.ini ansible/edge/playbook.yaml

# 2. Create the external docker network all stacks attach to
ssh ubuntu@139.99.135.40 'docker network create edge'

# 3. Start doco-cd (deploys docker/edge/* from this repo)
docker compose -f docker/edge/.doco-cd/docker-compose.app.yaml up -d
```

doco-cd polls this repo every hour and applies `docker/edge/01-08` stacks: crowdsec, towonel (hub + edge), envoy (production ingress + internal ACME certificate manager, see `03-envoy/README.md`), gatus, pocket-id, openbao, headscale and tailscale (`edge-vps` client).

## Host data directories

Host paths that stacks mount are declared in `ansible/edge/playbook.yaml`, so they can be reconciled without touching the Doco-CD stack:

```bash
ansible-playbook -i ansible/edge/hosts.ini ansible/edge/playbook.yaml --tags data-dirs
```

## Verification

- `ssh ubuntu@139.99.135.40` — key auth only, password auth disabled
- `docker ps` — envoy, envoy-cert-sync, caddy-acme, towonel-hub, crowdsec, gatus running
- `https://edge-doco-cd.goyangi.io` — doco-cd UI
- `https://edge-gatus.goyangi.io` — status page

The SSH hardening tasks are idempotent and can be reconciled without touching the Doco-CD stack:

```bash
ansible-playbook -i ansible/edge/hosts.ini ansible/edge/playbook.yaml --tags ssh
```

## Host firewall

The host runs ufw with a default-deny inbound policy and one allowlist: `22/tcp` (towonel tunnel
entry), `22222/tcp` (admin SSH), `80/tcp` and `443/tcp` (Envoy ingress/ACME), `3478/udp` (embedded DERP STUN)
and `51820/udp` (tunnel WireGuard). Open nothing else without deciding to expose it deliberately.

ufw alone is not the boundary on a Docker host: published container ports are DNAT'd and forwarded, so
they never traverse ufw's INPUT chain — only host listeners (`sshd` on 22222, and `docker-proxy` for the
IPv6 path) do. The IPv4 boundary lives in the `DOCKER-USER` chain, installed by the `firewall` tag:

```bash
ansible-playbook -i ansible/edge/hosts.ini ansible/edge/playbook.yaml --tags firewall
```

Two details in those rules are load-bearing:

- The match is on `--ctorigdstport`, the **original** destination port, not `--dport`. By the time a
  forwarded packet reaches `DOCKER-USER`, DNAT has already rewritten the destination to the
  container's internal port, so a `--dport` rule allows _any_ host port mapped onto a container
  listening on 80/443. Verified leaking before the fix: `docker run -p 9999:80 nginx` was reachable
  from the internet.
- The rules are scoped to `-i ens3`, so container-to-container, tunnel and host traffic (which arrives
  on a bridge) is untouched, and the trailing `-i ens3 -j DROP` is the actual default deny.

After a change, verify from outside that an unlisted port is unreachable and that every allowlisted
service still answers. `/root/edge-fw-backup/` holds the pre-firewall `after.rules`/`after6.rules` and
`/root/edge-fw-rollback.sh` disables ufw and restores them, for use if a change locks you out.

## Teardown

- Terminate the VPS in OVH console (Services → VPS → terminate) for prorated refund
- Delete the `towonel-edge` DNSEndpoint and the `towonel` item
