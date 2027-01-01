locals {
  managed_policies = toset([
    "bao-admin",
    "bootstrap",
    "ci-read",
    "eso-read",
    "forgejo-ci",
    "hermes-pod",
    "mac-mini",
    "mac-mini-admin",
    "openbao-backup",
    "ssh-signer",
    "work-mac",
  ])
}

resource "vault_policy" "this" {
  for_each = local.managed_policies

  name   = each.key
  policy = file("${path.module}/policies/${each.key}.hcl")
}
