# Human interactive access from the Mac mini, reached via AppRole login.
# Read/browse everything in the KV mount; write only where a generated value
# belongs and where an operator deliberately stages one. No sys/config or auth
# administration: that stays on the root token and the bootstrap scripts.
path "kv/data/*"     { capabilities = ["read", "list"] }
path "kv/metadata/*" { capabilities = ["read", "list"] }
path "kv/data/generated/*"     { capabilities = ["create", "update", "patch", "read", "delete", "list"] }
path "kv/metadata/generated/*" { capabilities = ["create", "update", "patch", "read", "delete", "list"] }
path "sys/mounts"              { capabilities = ["read"] }
path "sys/internal/ui/*"       { capabilities = ["read", "list"] }
path "sys/capabilities-self"   { capabilities = ["update"] }
path "auth/token/lookup-self"  { capabilities = ["read"] }
path "auth/token/renew-self"   { capabilities = ["update"] }
