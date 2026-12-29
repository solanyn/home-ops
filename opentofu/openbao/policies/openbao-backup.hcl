# NAS OpenBao backup: read one Raft snapshot only.
# The snapshot is encrypted on the NAS before off-host transfer; this role has
# no access to KV application secrets or cloud upload credentials.
path "sys/storage/raft/snapshot" {
  capabilities = ["read"]
}
