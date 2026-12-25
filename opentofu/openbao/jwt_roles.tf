resource "vault_jwt_auth_backend_role" "goyangi_eso" {
  backend         = "jwt"
  role_name       = "goyangi-eso"
  role_type       = "jwt"
  bound_audiences = ["openbao"]
  bound_subject   = "system:serviceaccount:external-secrets:external-secrets"
  user_claim      = "sub"
  token_policies  = ["eso-read"]
  token_ttl       = 3600
  token_max_ttl   = 0
}

resource "vault_jwt_auth_backend_role" "goyangi_hermes" {
  backend         = "jwt"
  role_name       = "goyangi-hermes"
  role_type       = "jwt"
  bound_audiences = ["openbao"]
  bound_subject   = "system:serviceaccount:ai:hermes"
  user_claim      = "sub"
  token_policies  = ["hermes-pod"]
  token_ttl       = 3600
  token_max_ttl   = 0
}

resource "vault_jwt_auth_backend_role" "ssh_signer_hermes" {
  backend         = "jwt"
  role_name       = "ssh-signer-hermes"
  role_type       = "jwt"
  bound_audiences = ["openbao"]
  bound_subject   = "system:serviceaccount:ai:hermes"
  user_claim      = "sub"
  token_policies  = ["ssh-signer"]
  token_ttl       = 300
  token_max_ttl   = 600
}
