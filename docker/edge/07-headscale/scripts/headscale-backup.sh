#!/bin/sh
# Offsite Headscale state backup: SQLite online backup + server keys -> age -> B2 (S3).
#
# Runs as a Doco-CD scheduled `one_off` job on the edge VPS, alongside the
# `openbao-backup` job and reusing its read-only AppRole. That role can only read
# `sys/storage/raft/snapshot` and `kv/data/backblaze` and cannot write, delete or
# restore, so the only capability this job needs is the B2 upload key. No new
# credential is introduced by this job.
#
# It protects three things that cannot be regenerated:
#   db.sqlite              users, nodes, routes, policy state
#   noise_private.key      the Tailscale control-plane identity
#   derp_server_private.key the embedded DERP node key
# Losing them means re-registering every node under a new server identity.
#
# Deliberately does NOT restore, write to OpenBao, or delete anything. Retention
# lives in the bucket lifecycle rule for the `headscale/` prefix.
set -eu

: "${BAO_ADDR:?BAO_ADDR is required}"
: "${BAO_ROLE_ID:?BAO_ROLE_ID is required}"
: "${B2_ENDPOINT:?B2_ENDPOINT is required}"
: "${B2_BUCKET:?B2_BUCKET is required}"
: "${BACKUP_PREFIX:?BACKUP_PREFIX is required}"
: "${AGE_RECIPIENT:?AGE_RECIPIENT is required}"
: "${DATA_DIR:?DATA_DIR is required}"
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
	for bin in age rclone curl jq sqlite3 tar; do
		command -v "$bin" >/dev/null 2>&1 || missing="$missing $bin"
	done
	[ -z "$missing" ] && return 0
	log "installing tools:$missing"
	apk add --no-cache --quiet age rclone curl jq sqlite tar >/dev/null 2>&1 ||
		die "could not install tools:$missing"
	for bin in age rclone curl jq sqlite3 tar; do
		command -v "$bin" >/dev/null 2>&1 || die "$bin still missing after install"
	done
}

install_tools

[ -r "$BAO_SECRET_ID_FILE" ] || die "AppRole secret ID not readable at $BAO_SECRET_ID_FILE"
[ -r "$DATA_DIR/db.sqlite" ] || die "no SQLite database at $DATA_DIR/db.sqlite"

workdir="$(mktemp -d)"
token=""
revoke() {
	if [ -n "$token" ]; then
		curl -fsS -X POST -H "X-Vault-Token: $token" \
			"$BAO_ADDR/v1/auth/token/revoke-self" >/dev/null 2>&1 || true
	fi
}
trap 'revoke; rm -rf "$workdir"' EXIT

# 1. Authenticate with the read-only backup AppRole (secret ID is bound to the edge network).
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

# 3. SQLite online backup: consistent single file even with the server running,
#    opened read-only so no journal is ever created next to the live database.
log "backing up sqlite database"
sqlite3 "file:$DATA_DIR/db.sqlite?mode=ro" ".backup '$workdir/db.sqlite'" ||
	die "sqlite backup failed"
integrity="$(sqlite3 "$workdir/db.sqlite" 'PRAGMA integrity_check;' 2>&1 || true)"
[ "$integrity" = "ok" ] || die "integrity_check on the backup copy returned: $integrity"
db_bytes="$(wc -c <"$workdir/db.sqlite" | tr -d ' ')"
log "database captured bytes=$db_bytes integrity=ok"

# 4. Collect the identities alongside it.
members="db.sqlite"
for key in noise_private.key derp_server_private.key; do
	if [ -r "$DATA_DIR/$key" ]; then
		cp -p "$DATA_DIR/$key" "$workdir/$key"
		members="$members $key"
		log "collected $key bytes=$(wc -c <"$workdir/$key" | tr -d ' ')"
	else
		log "WARNING: $key not present in $DATA_DIR"
	fi
done

# Credentials are no longer needed; drop the token before touching the network again.
revoke
token=""

# 5. Archive and encrypt before the data leaves the host.
archive="$workdir/headscale-state.tar.gz"
# shellcheck disable=SC2046  # word splitting is the point: only the keys that were copied
# shellcheck disable=SC2086  # members is a deliberate space-separated list
tar -czf "$archive" -C "$workdir" $members || die "tar failed"
for want in $members; do
	tar -tzf "$archive" | grep -qx "$want" || die "archive $name is missing $want"
done
log "archive members=$members"
rm -f "$workdir"/db.sqlite "$workdir"/*.key
archive_bytes="$(wc -c <"$archive" | tr -d ' ')"
log "archive built bytes=$archive_bytes"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
object="$(basename "$BACKUP_PREFIX")"
name="headscale-${stamp}.state.tar.gz.age"
encrypted="$workdir/$name"
log "encrypting to age recipient"
age -r "$AGE_RECIPIENT" -o "$encrypted" "$archive" || die "age encryption failed"
rm -f "$archive"
encrypted_bytes="$(wc -c <"$encrypted" | tr -d ' ')"
if [ "$encrypted_bytes" -le 128 ]; then
	die "encrypted output is implausibly small ($encrypted_bytes bytes)"
fi

# 6. Upload to B2 over the S3 API using only environment configuration.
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
