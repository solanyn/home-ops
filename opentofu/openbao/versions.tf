terraform {
  required_version = ">= 1.11.0"

  required_providers {
    # OpenBao's dedicated fork (openbao/terraform-provider-vault) has no
    # tagged release or registry publication yet; its main is behind the
    # upstream v5.14.0 tag and has no OpenBao-specific changes. Re-evaluate
    # when it has a release.
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}
