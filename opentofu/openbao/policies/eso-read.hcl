# External Secrets Operator: read every KV entry, and publish Kubernetes-generated
# credentials into an explicit allow-list of flat per-app entries (PushSecret
# merges a single property; ownership is recorded in the entry's custom_metadata).
path "kv/data/*" {
  capabilities = ["read", "list"]
}

path "kv/metadata/*" {
  capabilities = ["read", "list"]
}

# ESO PushSecret targets. Keep this list explicit: never widen it to kv/data/*.

path "kv/data/audiobookshelf" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/audiobookshelf" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/autobrr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/autobrr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/bazarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/bazarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/bindery" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/bindery" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/continuwuity" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/continuwuity" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/floppy" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/floppy" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/flux" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/flux" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/forgejo" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/forgejo" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/grafana" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/grafana" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/grimmory" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/grimmory" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/headlamp" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/headlamp" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/headplane" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/headplane" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/headscale" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/headscale" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/immich" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/immich" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/kavita" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/kavita" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/lidarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/lidarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/litellm" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/litellm" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/norish" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/norish" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/prowlarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/prowlarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/qui" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/qui" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/radarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/radarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/recyclarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/recyclarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/romarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/romarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/romm" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/romm" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/rustical" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/rustical" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/sabnzbd" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/sabnzbd" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/silo" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/silo" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/sonarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/sonarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/sportarr" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/sportarr" {
  capabilities = ["create", "update", "read"]
}

path "kv/data/suwayomi" {
  capabilities = ["create", "update", "patch", "read"]
}

path "kv/metadata/suwayomi" {
  capabilities = ["create", "update", "read"]
}
