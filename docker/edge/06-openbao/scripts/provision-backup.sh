#!/usr/bin/env bash
# Rotate the offsite backup AppRole secret ID and install it on the edge VPS.
#
# The secret ID is never printed: it is written to a mode-0600 temporary file,
# copied to the VPS, installed as a root-owned Compose secret, then removed.
# Previously issued secret IDs for the role are destroyed after the new one is
# installed, so only the VPS copy is valid.
#
# Requires BAO_TOKEN with permission to manage the role's secret IDs, e.g.
#   BAO_ADDR=https://bao.goyangi.io BAO_TOKEN=$(op read op://.../OPENBAO_ROOT_TOKEN) \
#     mise run //docker/edge:openbao-backup-provision
set -euo pipefail

host="${EDGE_HOST:?EDGE_HOST is required}"
user="${EDGE_USER:-ubuntu}"
port="${EDGE_PORT:-22222}"
key="${EDGE_KEY:-$HOME/.ssh/edge_ssh}"
role="${BAO_BACKUP_ROLE:-openbao-backup}"
bao_bin="${BAO_BIN:-bao}"
dest="${BAO_BACKUP_SECRET_ID_PATH:-/opt/openbao/backup/secret-id}"
staging="openbao-backup-secret-id.$$"

: "${BAO_ADDR:?BAO_ADDR is required}"
: "${BAO_TOKEN:?BAO_TOKEN is required}"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

json="$("$bao_bin" write -f -format=json "auth/approle/role/${role}/secret-id")"
printf '%s' "$json" | python3 -c 'import json,sys; sys.stdout.write(json.load(sys.stdin)["data"]["secret_id"])' >"$tmp"
new_accessor="$(printf '%s' "$json" | python3 -c 'import json,sys; sys.stdout.write(json.load(sys.stdin)["data"]["secret_id_accessor"])')"
unset json
[ -s "$tmp" ] || { echo "failed to issue a secret ID for ${role}" >&2; exit 1; }

scp -q -P "$port" -i "$key" -o IdentitiesOnly=yes "$tmp" "$user@$host:$staging"
rm -f "$tmp"

ssh -p "$port" -i "$key" -o IdentitiesOnly=yes "$user@$host" "
	set -euo pipefail
	sudo test -d '$(dirname "$dest")' || { printf '%s\n' 'missing $(dirname "$dest"); apply ansible/edge/playbook.yaml --tags data-dirs first' >&2; exit 1; }
	sudo install -m 0600 -o root -g root \"\$HOME/$staging\" '$dest'
	rm -f \"\$HOME/$staging\"
	sudo stat -c 'installed: %n mode=%a owner=%U:%G' '$dest'
"

# Retire every other secret ID for this role so only the installed one works.
# OpenBao's `list auth/approle/role/<role>/secret-id` returns secret ID accessors
# (the `secret-id-accessor` list endpoint returns nothing).
old_accessors="$("$bao_bin" list -format=json "auth/approle/role/${role}/secret-id" 2>/dev/null || true)"
printf '%s' "$old_accessors" | python3 -c '
import json, sys
raw = sys.stdin.read().strip()
accessors = json.loads(raw) if raw else []
if not isinstance(accessors, list):
    accessors = []
for accessor in accessors:
    print(accessor)
' | while read -r accessor; do
	[ -n "$accessor" ] || continue
	[ "$accessor" = "$new_accessor" ] && continue
	"$bao_bin" write "auth/approle/role/${role}/secret-id-accessor/destroy" \
		secret_id_accessor="$accessor" >/dev/null
	echo "revoked stale secret ID accessor ${accessor%%-*}"
done

echo "rotated: ${role} has one active secret ID, installed at ${host}:${dest}"
