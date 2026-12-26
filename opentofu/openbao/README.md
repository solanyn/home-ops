# OpenBao configuration

OpenTofu manages the declarative **configuration** of OpenBao: the KV v2 mount,
KV configuration, policies, and application JWT roles. It is reconciled by
tofu-controller (`kubernetes/apps/flux-system/tofu-controller/openbao`) using the
`hashicorp/vault` provider against `https://bao.goyangi.io`.

## Security boundary

- **Secret values are not managed here.** Never add `vault_kv_secret_v2` with
  `data_json` or read secret values into state. OpenBao KV data remains managed
  through the human/one-off procedures and External Secrets Operator.
- If a future change must write a KV value from OpenTofu, use the provider's
  **write-only** attributes (`data_json_wo` plus a version) so the value never
  lands in OpenTofu state. Prefer keeping secret values out of this root.
- The provider authenticates with a projected Kubernetes service-account JWT
  (`auth/jwt` role `tofu-openbao`, bound to `flux-system/tf-runner`). The
  bootstrap identity and JWT signing keys are created by
  `docker/edge/06-openbao/bootstrap.py`; this root does not manage its own
  bootstrap policy or role.
- The `tofu-openbao` policy is deliberately limited to the KV mount config,
  policies, and JWT roles, and has no delete capability on those paths.

## Provider compatibility

This root uses the pinned `hashicorp/vault` provider `5.14.0`. The OpenBao
project maintains a fork at `openbao/terraform-provider-vault`, but as of
2026-12-26 it has no git tags, releases, or registry publication, and its
`main` branch is behind the upstream `v5.14.0` tag with no OpenBao-specific
changes. Switching to a non-existent registry address would make the root
unreproducible; building the unreleased branch ourselves would also be older
than the currently published upstream release.

The provider is configured for OpenBao's API rather than Vault Enterprise:
`skip_child_token = true` uses the JWT login token directly, no Vault namespace
is configured, and this root deliberately limits itself to KV v2 mount/config,
policies, and application JWT roles. That set has been reconciled with no drift
against OpenBao 2.7.4. Before adopting the dedicated provider later, test it
against the existing state and confirm the resource addresses remain
compatible; avoid adding resources with known upstream/OpenBao divergence
unless they are canary-tested first.

## Adopting live resources

Existing live resources are adopted with the `import` blocks in `imports.tf`.
After a successful plan/apply the blocks can remain as documentation of the
import; `tofu plan` reports no changes.

```sh
cd opentofu/openbao
tofu init
tofu plan
```

The tofu-controller `Terraform` object runs this root every 10 minutes with
`approvePlan: auto`; state is stored in the shared Cloudflare R2 bucket
`opentofu-state` at `openbao/terraform.tfstate` (see `../README.md`). The runner
mounts a projected service-account token with audience `openbao` at
`/var/run/secrets/openbao/token`.

## Prerequisites after a cluster or OpenBao rebuild

1. Run `docker/edge/06-openbao/bootstrap.py` with a bootstrap token to create the
   JWT auth method, merge the cluster JWKS, and create the `tofu-openbao` role
   and policy.
2. Let tofu-controller reconcile this root to recreate/import the KV mount,
   policies, and application roles.

Do not put `tofu-openbao`'s policy or role in this root: it would be circular
and could remove the identity applying it.
