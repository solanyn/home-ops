resource "vault_mount" "ssh" {
  path = "ssh"
  type = "ssh"
}

resource "vault_ssh_secret_backend_role" "edge_ubuntu" {
  backend                 = vault_mount.ssh.path
  name                    = "edge-ubuntu"
  key_type                = "ca"
  allow_user_certificates = true
  allowed_users           = "ubuntu@edge"
  default_user            = "ubuntu@edge"
  allowed_extensions      = "permit-pty"
  allow_user_key_ids      = true
  ttl                     = 600
  max_ttl                 = 1800
}

resource "vault_ssh_secret_backend_role" "macmini_andrew" {
  backend                 = vault_mount.ssh.path
  name                    = "macmini-andrew"
  key_type                = "ca"
  allow_user_certificates = true
  allowed_users           = "andrew@mac-mini"
  default_user            = "andrew@mac-mini"
  allowed_extensions      = "permit-pty"
  allow_user_key_ids      = true
  ttl                     = 600
  max_ttl                 = 1800
}

resource "vault_ssh_secret_backend_role" "nas_andrew" {
  backend                 = vault_mount.ssh.path
  name                    = "nas-andrew"
  key_type                = "ca"
  allow_user_certificates = true
  allowed_users           = "andrew@nas"
  default_user            = "andrew@nas"
  allowed_extensions      = "permit-pty"
  allow_user_key_ids      = true
  ttl                     = 600
  max_ttl                 = 1800
}

resource "vault_ssh_secret_backend_role" "ucg_root" {
  backend                 = vault_mount.ssh.path
  name                    = "ucg-root"
  key_type                = "ca"
  allow_user_certificates = true
  allowed_users           = "root@ucg"
  default_user            = "root@ucg"
  allowed_extensions      = "permit-pty"
  allow_user_key_ids      = true
  ttl                     = 600
  max_ttl                 = 1800
}

resource "vault_ssh_secret_backend_role" "aurora_andrewc" {
  backend                 = vault_mount.ssh.path
  name                    = "aurora-andrewc"
  key_type                = "ca"
  allow_user_certificates = true
  allowed_users           = "andrewc@aurora"
  default_user            = "andrewc@aurora"
  allowed_extensions      = "permit-pty"
  allow_user_key_ids      = true
  ttl                     = 600
  max_ttl                 = 1800
}
