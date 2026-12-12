#!/bin/sh
# Offsite OpenBao backup: native Raft snapshot -> age encryption -> B2 (S3 API).
#
# Runs as a Doco-CD scheduled `one_off` job on the edge VPS. Reads its AppRole
# secret ID from a Compose secret and the B2 upload key from OpenBao itself, so
# no credential is stored in the compose file or the repository.
#
# Deliberately does NOT write to OpenBao, delete anything, or restore. Retention
# lives in the bucket lifecycle rule for the `openbao/` prefix.
set -eu

: "${BAO_ADDR:?BAO_ADDR is required}"
: "${BAO_ROLE_ID:?BAO_ROLE_ID is required}"
: "${B2_ENDPOINT:?B2_ENDPOINT is required}"
: "${B2_BUCKET:?B2_BUCKET is required}"
: "${BACKUP_PREFIX:?BACKUP_PREFIX is required}"
: "${AGE_RECIPIENT:?AGE_RECIPIENT is required}"
BAO_SECRET_ID_FILE="${BAO_SECRET_ID_FILE:-/run/secrets/openbao_backup_secret_id}"
LOG_FILE="${LOG_FILE:-}"

log() {
	line="$(date -u +%Y-%m-%dT%H:%M:%SZ) $*"
	printf '%s\n' "$line"
	if [ -n "$LOG_FILE" ] && [ -w "$(dirname "$LOG_FILE")" ]; then
		printf '%s\n' "$line" >>"$LOG_FILE"
	fi
}

die() {
	log "ERROR: $*"
	exit 1
}

install_tools() {
	missing=""
	for bin in age rclone curl jq; do
		command -v "$bin" >/dev/null 2>&1 || missing="$missing $bin"
	done
	[ -z "$missing" ] && return 0
	log "installing tools:$missing"
	apk add --no-cache --quiet age rclone curl jq ca-certificates >/dev/null 2>&1 ||
		die "could not install tools:$missing"
	for bin in age rclone curl jq; do
		command -v "$bin" >/dev/null 2>&1 || die "$bin still missing after install"
	done
}

install_tools

[ -r "$BAO_SECRET_ID_FILE" ] || die "AppRole secret ID not readable at $BAO_SECRET_ID_FILE"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

token=""
revoke() {
	if [ -n "$token" ]; then
		curl -fsS -X POST -H "X-Vault-Token: $token" \
			"$BAO_ADDR/v1/auth/token/revoke-self" >/dev/null 2>&1 || true
	fi
}
trap 'revoke; rm -rf "$workdir"' EXIT

# 1. Authenticate with the dedicated AppRole.
secret_id="$(cat "$BAO_SECRET_ID_FILE")"
login_payload="$(jq -cn --arg r "$BAO_ROLE_ID" --arg s "$secret_id" '{role_id:$r, secret_id:$s}')"
token="$(curl -fsS -X POST -H 'Content-Type: application/json' \
	--data "$login_payload" "$BAO_ADDR/v1/auth/approle/login" 2>/dev/null |
	jq -r '.auth.client_token // empty' 2>/dev/null || true)"
[ -n "$token" ] || die "AppRole login failed"
log "authenticated with role openbao-backup"

# 2. Read the B2 upload credential from OpenBao.
kv="$(curl -fsS -H "X-Vault-Token: $token" "$BAO_ADDR/v1/kv/data/backblaze")" ||
	die "could not read kv/backblaze"
b2_key_id="$(printf '%s' "$kv" | jq -r '.data.data.AWS_ACCESS_KEY_ID // empty')"
b2_app_key="$(printf '%s' "$kv" | jq -r '.data.data.AWS_SECRET_ACCESS_KEY // empty')"
[ -n "$b2_key_id" ] && [ -n "$b2_app_key" ] || die "B2 credential incomplete in kv/backblaze"

# 3. Take a native Raft snapshot.
snapshot="$workdir/openbao.snapshot.gz"
log "requesting Raft snapshot from $BAO_ADDR"
curl -fsS -H "X-Vault-Token: $token" -o "$snapshot" \
	"$BAO_ADDR/v1/sys/storage/raft/snapshot" || die "snapshot request failed"
[ -s "$snapshot" ] || die "snapshot is empty"
snapshot_bytes="$(wc -c <"$snapshot" | tr -d ' ')"
gzip -dc "$snapshot" >/dev/null 2>&1 || die "snapshot is not a valid gzip stream"
log "snapshot captured bytes=$snapshot_bytes"

# Credentials are no longer needed; drop the token before touching the network again.
revoke
token=""

# 4. Encrypt with the existing age recipient before the data leaves the host.
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
object="$(basename "$BACKUP_PREFIX")"
name="openbao-${stamp}.snapshot.gz.age"
encrypted="$workdir/$name"
log "encrypting to age recipient"
age -r "$AGE_RECIPIENT" -o "$encrypted" "$snapshot" || die "age encryption failed"
rm -f "$snapshot"
encrypted_bytes="$(wc -c <"$encrypted" | tr -d ' ')"

# 5. Upload to B2 over the S3 API using only environment configuration.
export RCLONE_CONFIG_B2_TYPE=s3
export RCLONE_CONFIG_B2_PROVIDER=Other
export RCLONE_CONFIG_B2_ENDPOINT="$B2_ENDPOINT"
export RCLONE_CONFIG_B2_ACCESS_KEY_ID="$b2_key_id"
export RCLONE_CONFIG_B2_SECRET_ACCESS_KEY="$b2_app_key"
export RCLONE_CONFIG_B2_NO_CHECK_BUCKET=true
export RCLONE_CONFIG_B2_ACL=private
unset b2_key_id b2_app_key kv

remote_path="$B2_BUCKET/$object/$name"
log "uploading to b2:$remote_path"
rclone copyto --no-traverse --stats-one-line --log-level ERROR \
	"$encrypted" "b2:$remote_path" || die "upload failed"

remote_bytes="$(rclone lsjson --no-mimetype --no-modtime "b2:$remote_path" 2>/dev/null |
	jq -r '.[0].Size // empty' 2>/dev/null || true)"
[ "$remote_bytes" = "$encrypted_bytes" ] ||
	die "upload verification failed (local=$encrypted_bytes remote=${remote_bytes:-unknown})"
log "uploaded object=$name bytes=$encrypted_bytes verified=true"
