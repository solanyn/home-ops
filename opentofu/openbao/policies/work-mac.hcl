# Work MacBook (work.internal). Read-only: that host consumes atuin, matrix,
# forgejo, litellm, huggingface and forge tokens; nothing there writes to OpenBao.
path "kv/data/*"     { capabilities = ["read", "list"] }
path "kv/metadata/*" { capabilities = ["read", "list"] }
