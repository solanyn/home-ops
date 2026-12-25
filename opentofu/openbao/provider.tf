provider "vault" {
  address          = var.openbao_address
  tls_server_name  = "bao.goyangi.io"
  skip_child_token = true

  auth_login_jwt {
    mount = "jwt"
    role  = "tofu-openbao"
    jwt   = file(var.openbao_jwt_file)
  }
}
