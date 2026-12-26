import {
  to = vault_mount.kv
  id = "kv"
}

import {
  to = vault_kv_secret_backend_v2.kv
  id = "kv/config"
}

import {
  to = vault_jwt_auth_backend_role.goyangi_eso
  id = "auth/jwt/role/goyangi-eso"
}

import {
  to = vault_jwt_auth_backend_role.goyangi_hermes
  id = "auth/jwt/role/goyangi-hermes"
}

import {
  to = vault_jwt_auth_backend_role.ssh_signer_hermes
  id = "auth/jwt/role/ssh-signer-hermes"
}

import {
  to = vault_policy.this["bao-admin"]
  id = "bao-admin"
}

import {
  to = vault_policy.this["bootstrap"]
  id = "bootstrap"
}

import {
  to = vault_policy.this["ci-read"]
  id = "ci-read"
}

import {
  to = vault_policy.this["eso-read"]
  id = "eso-read"
}

import {
  to = vault_policy.this["hermes-pod"]
  id = "hermes-pod"
}

import {
  to = vault_policy.this["mac-mini"]
  id = "mac-mini"
}

import {
  to = vault_policy.this["mac-mini-admin"]
  id = "mac-mini-admin"
}

import {
  to = vault_policy.this["openbao-backup"]
  id = "openbao-backup"
}

import {
  to = vault_policy.this["ssh-signer"]
  id = "ssh-signer"
}

import {
  to = vault_policy.this["work-mac"]
  id = "work-mac"
}

import {
  to = vault_mount.ssh
  id = "ssh"
}

import {
  to = vault_ssh_secret_backend_role.edge_ubuntu
  id = "ssh/roles/edge-ubuntu"
}

import {
  to = vault_ssh_secret_backend_role.macmini_andrew
  id = "ssh/roles/macmini-andrew"
}

import {
  to = vault_ssh_secret_backend_role.nas_andrew
  id = "ssh/roles/nas-andrew"
}

import {
  to = vault_ssh_secret_backend_role.ucg_root
  id = "ssh/roles/ucg-root"
}

import {
  to = vault_auth_backend.approle
  id = "approle"
}

import {
  to = vault_approle_auth_backend_role.mac_mini
  id = "auth/approle/role/mac-mini"
}

import {
  to = vault_approle_auth_backend_role.openbao_backup
  id = "auth/approle/role/openbao-backup"
}

import {
  to = vault_approle_auth_backend_role.ssh_signer_mac
  id = "auth/approle/role/ssh-signer-mac"
}

import {
  to = vault_approle_auth_backend_role.work_mac
  id = "auth/approle/role/work-mac"
}

import {
  to = vault_jwt_auth_backend.jwt_github
  id = "jwt-github"
}

import {
  to = vault_jwt_auth_backend_role.home_ops_ci
  id = "auth/jwt-github/role/home-ops-ci"
}
