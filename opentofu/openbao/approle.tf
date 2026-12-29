resource "vault_auth_backend" "approle" {
  path = "approle"
  type = "approle"
}

resource "vault_approle_auth_backend_role" "mac_mini" {
  backend        = vault_auth_backend.approle.path
  role_name      = "mac-mini"
  bind_secret_id = true
  token_policies = ["mac-mini", "mac-mini-admin"]
  token_ttl      = 3600
  token_max_ttl  = 14400
  token_num_uses = 0
}

resource "vault_approle_auth_backend_role" "openbao_backup" {
  backend               = vault_auth_backend.approle.path
  role_name             = "openbao-backup"
  bind_secret_id        = true
  token_policies        = ["openbao-backup"]
  token_ttl             = 300
  token_max_ttl         = 900
  token_num_uses        = 10
  secret_id_bound_cidrs = ["172.18.0.0/16", "172.16.7.0/24", "192.168.42.9/32"]
  token_bound_cidrs     = ["172.18.0.0/16", "172.16.7.0/24", "192.168.42.9/32"]
}

resource "vault_approle_auth_backend_role" "ssh_signer_mac" {
  backend        = vault_auth_backend.approle.path
  role_name      = "ssh-signer-mac"
  bind_secret_id = true
  token_policies = ["ssh-signer"]
  token_ttl      = 300
  token_max_ttl  = 600
  token_num_uses = 0
}

resource "vault_approle_auth_backend_role" "work_mac" {
  backend        = vault_auth_backend.approle.path
  role_name      = "work-mac"
  bind_secret_id = true
  token_policies = ["work-mac"]
  token_ttl      = 3600
  token_max_ttl  = 14400
  token_num_uses = 0
}
