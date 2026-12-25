# Hermes agent pod (ai/hermes): read-only on the KV mount
path "kv/data/*" { capabilities = ["read", "list"] }
path "kv/metadata/*" { capabilities = ["read", "list"] }
