# Offsite OpenBao backup job: read a Raft snapshot and the B2 upload credential.
# No write, no delete, no restore, no other secret paths.
path "sys/storage/raft/snapshot" {
  capabilities = ["read"]
}

path "kv/data/backblaze" {
  capabilities = ["read"]
}
