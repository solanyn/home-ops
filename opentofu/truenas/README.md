# TrueNAS infrastructure

This root is reconciled by tofu-controller and owns the TrueNAS custom app
that runs Doco-CD. Doco-CD remains the owner of the child Compose stacks under
`docker/truenas/` in the Git repository.

## Ownership boundary

- OpenTofu: TrueNAS custom app, datasets, buckets, Cloud Sync tasks and the
  host NIC MTU.
- Doco-CD: every child stack discovered below `docker/truenas/`.
- Renovate: image updates in the Doco-CD bootstrap and child stack manifests.
- Manually bootstrapped: the Cloudflare R2 off-site buckets. They are not
  managed by this root or by a cluster-hosted OpenTofu state, so a cluster loss
  cannot remove the destination of the cluster's backups. See "Off-site
  replication to Cloudflare R2" below.

The host NIC lives in the nested `network/` root because the `deevus/truenas`
provider used by the main root has no interface resource. The nested root uses
the official `truenas/truenas` provider and is reconciled by the separate
`truenas-network` Terraform object.

The Doco-CD bootstrap Compose definition is stored at
`doco-cd-compose.yaml` and must clone the repository and use
`./docker/truenas/` as its deployment base directory.

Before enabling reconciliation, import the existing app:

```text
tofu import truenas_app.doco_cd doco-cd
```

The TrueNAS API key is sourced from the `TRUENAS_API_KEY` field in the `truenas` 1Password item via External Secrets. The provider uses WebSocket authentication with SSH retained as the required fallback for file operations.

`truenas_secret` contains the TrueNAS SSH credentials, the Connect credentials JSON and Connect token, plus the TrueNAS API key and Doco-CD webhook secret. The Connect credentials, token and API key are written to TrueNAS or consumed by the tofu-controller, so remote tofu-controller state must be encrypted and access-controlled. This root stores state in the shared Cloudflare R2 bucket `opentofu-state` at `truenas/terraform.tfstate`; its sibling nested root uses `truenas-network/terraform.tfstate` (see `../README.md`).

## Pool recovery

Middlewared imports `world` once at boot. If the disk is not ready in time the
import fails and the pool stays offline, which also leaves NFS, S3 and the
Docker applications down. Use the recovery tasks:

```text
mise run //:truenas-pool-reimport
```

The task is idempotent: it does nothing when `world` is online and mounted, and
otherwise calls `pool.reimport` to re-run the import, mount and service setup.
It is a manual runbook step; it does not run automatically at boot.

## Off-site replication to Cloudflare R2

`cloudsync.tf` mirrors the Kopiur kopia repository to Cloudflare R2 bucket
`kopiur`, CloudNativePG barman backups to `cloudnative-pg`, and Hermes session
archives to `hermes-sessions`, so the backups survive loss of the NAS or
cluster. These names match the live versitygw buckets. `bronze` (large raw
ingest data) and `forgejo` (current contents are disposable actions logs and
avatars) are deliberately not mirrored here; back up selected live lake tables
or Forgejo objects separately if they become authoritative. The old Backblaze
B2 credential is retained in TrueNAS while the B2 buckets are kept as a
rollback copy.

The live Kopiur repository is served by versitygw from its POSIX backend, so
the mirrored path is `/mnt/world/versitygw/data/kopiur` (versitygw maps
`VGW_BACKEND_ARGS=/mnt/data` to `/mnt/world/versitygw/data`). Do not use
`/mnt/world/kopiur` — that holds a superseded repository manifest, not live data.

The managed tasks use `transfer_mode = "sync"`, not `copy`. Data flows one way
— cluster -> NAS -> R2 — so the cluster is always the source of truth and the
NAS bucket is a derived copy. Mirroring it exactly keeps R2 bounded to the same
retention window instead of accumulating a base backup per day forever.

### Bootstrap and credential ownership

The R2 buckets are a one-time bootstrap, not managed by this root. Creating the
bucket that stores cluster state from inside the cluster root would make the
root depend on its own state bucket. The existing R2 buckets are therefore
listed here for documentation only and created with the account credentials
stored in OpenBao:

- KV path: `kv/cloudflare`
- S3 endpoint: `CLOUDFLARE_R2_API_ENDPOINT`
- access key: `CLOUDFLARE_WEBSITE_R2_ACCESS_KEY_ID`
- secret key: `CLOUDFLARE_WEBSITE_R2_SECRET_ACCESS_KEY`

The credential is read into process memory, never placed in Git or a plan
variable. The bucket set is:

- `kopiur` — Kopiur kopia repository mirror.
- `cloudnative-pg` — CloudNativePG barman object-store mirror.
- `hermes-sessions` — Hermes session archive mirror.

To bootstrap a missing bucket from a trusted workstation with OpenBao auth,
pass the values through the environment without echoing them:

```sh
export AWS_ACCESS_KEY_ID="$(bao kv get -field=CLOUDFLARE_WEBSITE_R2_ACCESS_KEY_ID kv/cloudflare)"
export AWS_SECRET_ACCESS_KEY="$(bao kv get -field=CLOUDFLARE_WEBSITE_R2_SECRET_ACCESS_KEY kv/cloudflare)"
export AWS_ENDPOINT_URL="$(bao kv get -field=CLOUDFLARE_R2_API_ENDPOINT kv/cloudflare)"
aws s3api head-bucket --bucket kopiur --region auto || \
  aws s3api create-bucket --bucket kopiur --region auto
```

Use the same `head-bucket`/`create-bucket` sequence for `cloudnative-pg` and
`hermes-sessions`. Do not use `ListBuckets` output or object names from this
file as the source of truth; verify the live bucket list before creating
anything. Network access to R2 is HTTPS; no public access or custom domain is
required.

`truenas-secret` receives the R2 credential through the `truenas` ExternalSecret
as exactly three fields (`cloudflare_r2_access_key_id`,
`cloudflare_r2_secret_access_key`, `cloudflare_r2_endpoint`) alongside the
TrueNAS and retained Backblaze fields. The `truenas` Terraform object passes
only those three variables to the tofu-controller runner; do not broaden the
`cloudflare` extract to the whole KV path, because that path also contains
Cloudflare DNS, tunnel and website tokens.

> The account currently uses the existing `CLOUDFLARE_WEBSITE_R2_*` R2
> credential because it is the only R2-capable credential in OpenBao. Replace
> it with a dedicated bucket-scoped R2 credential when one is created, and
> rotate the shared credential; do not add the Cloudflare API credential to the
> `truenas-secret` Kubernetes Secret.

### Restore and rollback

Because `sync` deletes at the destination, **disable the Cloud Sync tasks
before a restore**. Otherwise the mirror reconciles the restored state back
toward what the NAS currently holds.

Restore, in order:

1. Disable the Cloud Sync tasks, so the mirror cannot overwrite restored data.
2. Stop anything writing to the repository.
3. Pull R2 `kopiur` back to `/mnt/world/versitygw/data/kopiur`
   (a reverse Cloud Sync task, or `rclone copy`).
4. Start versitygw, then confirm the bucket lists the expected shard prefixes.
5. Point Kopiur at the repository and restore workloads from snapshots.

For rollback to Backblaze, point the two tasks back at the retained
`backblaze-homelab` credential and their original B2 bucket names, then confirm
the B2 copy before relying on it. The B2 buckets are not pruned by this root.

versitygw is pinned by tag and digest because the on-disk shard layout is what
the restore depends on; an unexpected `:latest` upgrade could change it.
