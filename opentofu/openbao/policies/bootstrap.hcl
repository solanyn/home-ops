# doco-cd openbao bootstrap job: create/update the ESO wiring only
path "sys/mounts"                { capabilities = ["read"] }
path "sys/mounts/kv"             { capabilities = ["read", "create", "update"] }
path "sys/auth"                  { capabilities = ["read"] }
path "sys/auth/jwt"              { capabilities = ["read", "create", "update"] }
path "sys/policies/acl/eso-read" { capabilities = ["read", "create", "update"] }
path "kv/config"                 { capabilities = ["read", "create", "update"] }
path "auth/jwt/config"           { capabilities = ["read", "create", "update"] }
path "auth/jwt/role/goyangi-eso" { capabilities = ["read", "create", "update"] }
# The job renews its own token on each run so it never expires between deploys.
path "auth/token/renew-self"     { capabilities = ["update"] }
