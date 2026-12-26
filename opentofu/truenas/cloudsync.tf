# Off-site replication of the cluster's backup artifacts to Cloudflare R2.
#
# Data flow is one-directional: cluster -> NAS (versitygw) -> R2. The cluster is
# always the source of truth; the NAS bucket is a derived copy, and R2 mirrors
# that derived copy. Nothing is ever written back up the chain during normal
# operation, so a `sync` (delete-at-destination) is safe and keeps R2 bounded:
# both sources are already retention-pruned, so mirroring them exactly means R2
# cannot grow without bound.
#
# During a restore, disable the Cloud Sync tasks first. Otherwise the mirror
# will reconcile the restored state back toward whatever the NAS currently
# holds and can delete objects mid-restore.
#
# Paths are the versitygw POSIX backend directories, because VGW_BACKEND_ARGS
# is /mnt/data mounted from /mnt/world/versitygw/data. A file-level mirror of
# the bucket directory is therefore equivalent to mirroring the bucket itself,
# and a restore is: pull R2 -> the same directory -> start versitygw.

locals {
  # Bucket directories behind the versitygw POSIX backend. Keeping these
  # derived from the compose VGW_BACKEND_ARGS mount avoids inventing a second
  # path, and keeps both tasks visibly relative to the same root.
  versitygw_data_root  = "/mnt/world/versitygw/data"
  kopiur_repo_path     = "${local.versitygw_data_root}/kopiur"
  cnpg_backup_path     = "${local.versitygw_data_root}/cloudnative-pg"
  hermes_sessions_path = "${local.versitygw_data_root}/hermes-sessions"
}

# Adopt the pre-existing UI-created credential rather than recreating it, so
# the key already scoped to this bucket keeps working. Id 3 is the
# `backblaze-homelab` credential that the removed UI task used; it must be
# adopted, because creating a second credential with the same name fails with
# "Object with this name already exists".
import {
  to = truenas_cloudsync_credentials.b2
  id = "3"
}

resource "truenas_cloudsync_credentials" "b2" {
  name = "backblaze-homelab"

  b2 {
    account = var.backblaze_account_id
    key     = var.backblaze_application_key
  }

  lifecycle {
    # Keep the old credential while the B2 buckets are retained for rollback.
    prevent_destroy = true
  }
}

# Cloudflare R2 credential used by the off-site Cloud Sync tasks. The R2
# buckets are bootstrapped manually; they are not managed by this root (see
# README) so this cluster-managed root does not depend on resources whose
# state lives in the cluster.
resource "truenas_cloudsync_credentials" "r2" {
  name = "cloudflare-r2-homelab"

  s3 {
    access_key_id     = var.cloudflare_r2_access_key_id
    secret_access_key = var.cloudflare_r2_secret_access_key
    endpoint          = var.cloudflare_r2_endpoint
    region            = "auto"
  }

  lifecycle {
    prevent_destroy = true
  }
}

moved {
  from = truenas_cloudsync_task.kopiur_b2
  to   = truenas_cloudsync_task.kopiur_r2
}

# Kopiur kopia repository: snapshots of every backed-up cluster PVC.
resource "truenas_cloudsync_task" "kopiur_r2" {
  description = "Kopiur repository off-site copy to Cloudflare R2"
  path        = local.kopiur_repo_path
  # id is a String and credentials is a Number; the provider coerces, but the
  # value is only known after apply so it must not be wrapped in tonumber().
  credentials   = truenas_cloudsync_credentials.r2.id
  direction     = "push"
  transfer_mode = "sync"

  # Nightly, shortly after kopia's own maintenance window (03:00 quick /
  # 06:00 full in Australia/Sydney) has settled.
  schedule {
    minute = "30"
    hour   = "4"
  }
  s3 {
    bucket = "kopiur"
    folder = ""
  }

  # No bwlimit: TrueNAS 25.10 expects bwlimit as a schedule list
  # ([{time = "18:00", bandwidth = ...}]), which the provider still sends as a
  # plain string, so setting it fails with
  #   cloud_sync_create.bwlimit.0.time: Time should be in 24 hour format
  # Set a limit in the TrueNAS UI if the nightly run needs throttling.
  transfers = 4
  enabled   = true

  # Skip versitygw internals that are not part of the repository image.
  exclude = [".sgwtmp/**", ".vgwlocks/**", ".DS_Store"]
}

moved {
  from = truenas_cloudsync_task.cnpg_b2
  to   = truenas_cloudsync_task.cnpg_r2
}

# CloudNativePG barman object store: daily base backups plus WAL, pruned to
# 14 days by barman's own retentionPolicy. Because that policy already bounds
# the source, `sync` keeps R2 at roughly the same ~23 GiB instead of growing
# by one ~1 GiB base backup per day forever.
resource "truenas_cloudsync_task" "cnpg_r2" {
  description   = "CloudNativePG backups off-site copy to Cloudflare R2"
  path          = local.cnpg_backup_path
  credentials   = truenas_cloudsync_credentials.r2.id
  direction     = "push"
  transfer_mode = "sync"

  # Stagger an hour after the Kopiur task so the two do not compete for the
  # uplink. barman takes its daily base backup at 00:00 UTC.
  schedule {
    minute = "30"
    hour   = "5"
  }
  s3 {
    bucket = "cloudnative-pg"
    folder = ""
  }

  transfers = 4
  enabled   = true

  exclude = [".sgwtmp/**", ".vgwlocks/**", ".DS_Store"]
}

# Hermes session archives: redacted gzipped JSONL written by the Hermes archive
# job, bounded on the source side. Kept separate from the cluster backup chains
# because the archive is small and not reproducible from the cluster.
resource "truenas_cloudsync_task" "hermes_sessions_r2" {
  description   = "Hermes session archives off-site copy to Cloudflare R2"
  path          = local.hermes_sessions_path
  credentials   = truenas_cloudsync_credentials.r2.id
  direction     = "push"
  transfer_mode = "sync"

  # Stagger after the Kopiur and CNPG copies.
  schedule {
    minute = "30"
    hour   = "7"
  }
  s3 {
    bucket = "hermes-sessions"
    folder = ""
  }

  transfers = 4
  enabled   = true

  exclude = [".sgwtmp/**", ".vgwlocks/**", ".DS_Store"]
}
