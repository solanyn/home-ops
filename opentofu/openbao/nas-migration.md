# Moving OpenBao from the edge VPS to the NAS

Status: **prepared, not executed.** This is the working plan; the OpenTofu root
now carries the full non-secret configuration inventory so a NAS instance can be
recreated and reconciled, but no NAS stack, DNS change, or cutover has happened.

## Current state (edge VPS)

- `docker/edge/06-openbao/docker-compose.yaml`: `quay.io/openbao/openbao:2.7.4`,
  Raft storage at `/opt/openbao/data` on the VPS disk, static auto-unseal from
  `OPENBAO_STATIC_SEAL_KEY` (`op://edge/openbao/OPENBAO_STATIC_SEAL_KEY`), plain
  HTTP listener on the private `edge` network, `audit "file" "default"` to
  stdout in `config/config.hcl`.
- `bao.goyangi.io` is terminated by Caddy on the VPS (mTLS `verify_if_given`
  for the device CA, forwarded as `Client-Cert`); OpenBao never listens on the
  host. Reverse proxy config is in the edge Caddy/Envoy stack.
- Backups: the `openbao-backup` one-off container in the same stack (Doco-CD job
  `17 3 * * *`) logs in with AppRole `openbao-backup` (secret ID file on the
  VPS, CIDR-bound to the `edge` network `172.18.0.0/16`), takes a Raft snapshot,
  encrypts with age and uploads to B2 `goyangi-edge` (bucket must stay
  untouched).
- Configuration ownership after this change:
    - OpenTofu (`opentofu/openbao`): KV v2 + SSH mounts, SSH CA roles, AppRole
      backend + roles, `jwt-github` backend + CI role, policies, application JWT
      roles (15 original imports + 12 new: 27 total).
    - `docker/edge/06-openbao/bootstrap.py`: `jwt/` backend and validation keys,
      `tofu-openbao` policy + role.
    - Manual/bootstrap: `oidc/` backend + `admin` role (Pocket ID login).
    - In storage: SSH CA keypair, KV data, audit device (declared in `config.hcl`).
- Consumers: External Secrets Operator, tofu-controller (`tf-runner` JWT),
  hermes pod, macs (`baoRender`), SSH certificate signer on all hosts, GitHub
  Actions via `jwt-github`/`home-ops-ci`, headscale/openbao backup jobs, and
  human UI login via OIDC.

## Target shape (to confirm before building)

- New stack `docker/truenas/08-openbao` (Doco-CD auto-discovery), same image
  pin, Raft data on a NAS dataset (NVMe/SSD preferred; not the HDD `world`
  pool), same static seal key value so the Raft snapshot opens.
- `node_id` becomes `nas-openbao-1`; `api_addr` stays `https://bao.goyangi.io`.
- No published port: the listener stays on the stack's private network.

### Exposure decision

`bao.goyangi.io` must remain reachable by GitHub Actions (OIDC token exchange),
which cannot join the tailnet, so a fully tailnet-only listener breaks CI.
Options:

| Option                                                  | Who terminates TLS           | Notes                                                                                                                                                                |
| ------------------------------------------------------- | ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **A. Cloudflare Tunnel from NAS**                       | Cloudflare edge              | CF sees plaintext tokens/writes; require Cloudflare Access (service tokens/mTLS) on every path, or restrict by path/identity. Removes the VPS mTLS-termination path. |
| **B. Keep Caddy on the VPS, proxy over tailnet to NAS** | VPS Caddy                    | DNS unchanged, client-cert check preserved, but the VPS still sees every token/secret write — defeats the isolation motive.                                          |
| **C. NAS TLS listener + port-forward**                  | OpenBao (TLS 1.3, PQ hybrid) | Needs IPv6/inbound port on the home connection; not currently set up.                                                                                                |
| **D. Tailnet-only**                                     | OpenBao                      | Best for isolation but breaks GitHub Actions; would need a non-tailnet path for CI only.                                                                             |

Recommendation:

- If CI must call `bao.goyangi.io` publicly, use **A** with Access enforcement,
  and keep the tailnet listener as the authoritative in-cluster path.
- If the CI usage can move or be dropped, **D** is the strongest.
- **B** only as a temporary cutover/proof step, never as the end state.

Post-quantum: choose a TLS front that offers PQ key exchange (TLS 1.3 hybrid);
note that tailnet/WireGuard hops are not PQ.

## Migration steps

1. **Lock config ownership.**
    - Apply the OpenTofu root (`tofu plan` shows 27 imports, 0 changes) after
      refreshing the `tofu-openbao` policy via `bootstrap.py` (the policy gained
      mount/auth/role/ssh/sudo paths).
    - Confirm no drift on the next reconcile; `bootstrap.py` reports in sync.
2. **Prove the snapshot restores.**
    - Take a fresh snapshot (`bao operator raft snapshot save` or the backup job).
    - Restore into a throwaway OpenBao (VM/container) with the same seal key;
      verify mounts, policies, roles, SSH CA (`ssh/config/ca` fingerprint),
      representative KV reads, and a JWT login.
    - A backup that has not been restored is not a restore path.
3. **Build the NAS stack** in `docker/truenas/08-openbao`:
    - compose + config rendering (seal key via `docker/truenas/.doco-cd.yaml`
      `OPENBAO_STATIC_SEAL_KEY: op://kubernetes/openbao/OPENBAO_STATIC_SEAL_KEY`;
      the NAS Doco-CD token reads `kubernetes`, which already holds the seal
      key — no new vault needed);
    - host data directory ownership in the NAS setup (TrueNAS compose) or the
      equivalent NixOS tmpfiles rule if the Nix NAS rewrite lands first;
    - verify it starts uninitialized, then sealed on restore.
4. **Relocate backups.**
    - Update AppRole `openbao-backup` `secret_id_bound_cidrs`/`token_bound_cidrs`
      in OpenTofu to the NAS docker network CIDR, re-provision the secret ID
      (`mise run //docker/edge:openbao-backup-provision` adapted), and move the
      `openbao-backup` job labels into the NAS stack. Test a snapshot upload
      end to end and restore it.
5. **Cutover.**
    - Announce a short write freeze; take the final VPS snapshot.
    - On the NAS: start fresh, `bao operator raft snapshot restore <file>`
      (uses the same seal key), unseal if needed.
    - Verify on the NAS before touching DNS: `sys/health`, mounts, policies,
      AppRole/JWT logins, KV sample read, SSH sign, tofu-controller plan = no
      changes, ESO sync healthy.
    - Switch `bao.goyangi.io` (DNS or Cloudflare Tunnel) to the NAS; watch ESO,
      tofu-controller, hermes, macs, CI, SSH signer.
    - Keep the VPS instance stopped but intact and its data + seal key in place
      for the rollback window (suggest 7 days); then remove
      `docker/edge/06-openbao` and the Caddy route and delete the VPS Raft data.
6. **Rollback.** Flip DNS/tunnel back to the VPS, start the VPS container. Any
   writes made only on the NAS after cutover would need a snapshot back.

## Acceptance checks

- [ ] `tofu plan` on `opentofu/openbao` is 0 changes after imports.
- [ ] `docker/edge/06-openbao/bootstrap.py` drift check is clean.
- [ ] Snapshot restore into a throwaway instance succeeds and all logins work.
- [ ] `bao.goyangi.io/v1/sys/health` 200 after DNS switch; ESO and
      tofu-controller reconcile without errors.
- [ ] SSH certificate minting works (`ssh-signer-hermes` → `edge-ubuntu` and
      the other roles); `ssh/config/ca` fingerprint unchanged.
- [ ] Backup job on the NAS produces a snapshot and it restores.
- [ ] GitHub Actions `ci-read` path still authenticates.
- [ ] VPS has no OpenBao listener/container and no leftover seal key file once
      rollback window closes.

## Open decisions

- Exposure option (A/B/C/D) and the Cloudflare Access policy if A.
- Whether the NAS stays TrueNAS for this stack or waits for the Nix NAS work.
- Whether the VPS keeps its `ssh-signer`/SSH CA bootstrap path after the move
  (it only needs OpenBao over the chosen ingress).
- Whether `jwt-github` stays public or CI moves to a narrower path.
