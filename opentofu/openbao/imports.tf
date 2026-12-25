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
