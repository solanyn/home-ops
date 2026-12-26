provider "vault" {
  address         = var.openbao_address
  tls_server_name = "bao.goyangi.io"
  # OpenBao auth tokens are used directly; this also keeps the response path
  # compatible when the identity token cannot create Vault child tokens.
  skip_child_token = true

  auth_login_jwt {
    mount = "jwt"
    role  = "tofu-openbao"
    jwt   = file(var.openbao_jwt_file)
  }
}
