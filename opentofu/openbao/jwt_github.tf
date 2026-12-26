resource "vault_jwt_auth_backend" "jwt_github" {
  path               = "jwt-github"
  type               = "jwt"
  oidc_discovery_url = "https://token.actions.githubusercontent.com"
}

resource "vault_jwt_auth_backend_role" "home_ops_ci" {
  backend         = vault_jwt_auth_backend.jwt_github.path
  role_name       = "home-ops-ci"
  role_type       = "jwt"
  bound_audiences = ["https://github.com/solanyn"]
  bound_claims    = { repository = "solanyn/home-ops" }
  user_claim      = "sub"
  token_policies  = ["ci-read"]
  token_ttl       = 900
  token_max_ttl   = 1800
}
