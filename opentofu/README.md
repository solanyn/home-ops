# OpenTofu roots

All OpenTofu roots are reconciled by tofu-controller in `flux-system`. Each
Terraform object uses a standalone Cloudflare R2 S3 backend for state instead of
a Kubernetes Secret, so losing the cluster does not lose the only copy of state.

## State backend

The bucket is `opentofu-state` in Cloudflare R2, bootstrapped manually with the
account R2 credentials in OpenBao:

- KV path: `kv/cloudflare`
- S3 endpoint: `CLOUDFLARE_R2_API_ENDPOINT`
- access key: `CLOUDFLARE_WEBSITE_R2_ACCESS_KEY_ID`
- secret key: `CLOUDFLARE_WEBSITE_R2_SECRET_ACCESS_KEY`

The bucket is outside the cluster and is not managed by any cluster-hosted
OpenTofu root. The bucket configuration still uses the shared website R2
credential because it is the only R2-capable credential in OpenBao; create a
dedicated bucket-scoped credential and rotate this one when practical.

Each Terraform object writes its state to a root-specific key:

| Root                       | Terraform object              | Key                                 |
| -------------------------- | ----------------------------- | ----------------------------------- |
| `opentofu/openbao`         | `flux-system/openbao`         | `openbao/terraform.tfstate`         |
| `opentofu/truenas`         | `flux-system/truenas`         | `truenas/terraform.tfstate`         |
| `opentofu/truenas/network` | `flux-system/truenas-network` | `truenas-network/terraform.tfstate` |
| `opentofu/unifi`           | `network/unifi`               | `unifi/terraform.tfstate`           |

The backend uses `use_lockfile = true` (R2 conditional writes support this) and
path-style S3 requests. The R2 access and secret keys are projected from OpenBao
into `tofu-state-r2` Secrets by External Secrets in `flux-system` and `network`
respectively; the keys never appear in Terraform state or Git.

## Bootstrap and migration

The bucket is created once from a trusted machine using the same OpenBao-backed
R2 credential as the backup buckets:

```sh
export AWS_ACCESS_KEY_ID="$(bao kv get -field=CLOUDFLARE_WEBSITE_R2_ACCESS_KEY_ID kv/cloudflare)"
export AWS_SECRET_ACCESS_KEY="$(bao kv get -field=CLOUDFLARE_WEBSITE_R2_SECRET_ACCESS_KEY kv/cloudflare)"
export AWS_ENDPOINT_URL="$(bao kv get -field=CLOUDFLARE_R2_API_ENDPOINT kv/cloudflare)"
aws s3api head-bucket --bucket opentofu-state --region auto || \
  aws s3api create-bucket --bucket opentofu-state --region auto
```

To migrate an existing root from the Kubernetes backend, copy its
`tfstate-<workspace>-<name>` Secret's `tfstate` field to the corresponding R2
key as decompressed JSON **before** changing the Terraform object's backend.
This makes initialization adopt the existing remote state instead of starting
from an empty state. The old Kubernetes Secrets are retained as a rollback
copy; they are not updated after the switch to R2.

## Recovery

If the cluster is rebuilt, recreate the `tofu-state-r2` Secrets from OpenBao and
start with the Terraform objects; the remote state is already in R2. If the
state bucket is lost, upload the retained pre-migration `tfstate-default-*`
state JSON back to its R2 key before allowing any `approvePlan: auto`
reconciliation to run.
