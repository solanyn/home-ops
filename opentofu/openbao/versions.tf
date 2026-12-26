terraform {
  required_version = ">= 1.11.0"

  required_providers {
    # OpenBao's dedicated fork (openbao/terraform-provider-vault) has no
    # tagged release or registry publication yet; its main currently tracks
    # the same upstream 5.14.0 code. Re-evaluate when it has a release.
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}
