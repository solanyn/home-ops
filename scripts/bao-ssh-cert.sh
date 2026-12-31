#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
usage: bao-ssh-cert.sh <role> <target> [command...]
roles: nas-andrew macmini-andrew edge-ubuntu ucg-root
EOF
}

if [[ $# -lt 2 ]]; then
  usage
  exit 2
fi

role=$1
shift

case "$role" in
  nas-andrew|macmini-andrew|edge-ubuntu|ucg-root) ;;
  *)
    echo "unsupported SSH role: $role" >&2
    usage
    exit 2
    ;;
esac

target=$1
shift

env_file="${SSH_SIGNER_ENV:-$HOME/.config/openbao/ssh-signer.env}"
if [[ ! -f "$env_file" ]]; then
  echo "missing OpenBao SSH signer environment: $env_file" >&2
  exit 1
fi

mode="$(stat -c '%a' "$env_file" 2>/dev/null || stat -f '%Lp' "$env_file")"
if [[ "$mode" != "600" ]]; then
  echo "refusing $env_file with mode $mode; expected 600" >&2
  exit 1
fi

for tool in curl jq bao ssh ssh-keygen; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "required tool not found: $tool" >&2
    exit 1
  }
done

set -a
# shellcheck disable=SC1090
source "$env_file"
set +a

: "${BAO_ROLE_ID:?BAO_ROLE_ID is not set in $env_file}"
: "${BAO_SECRET_ID:?BAO_SECRET_ID is not set in $env_file}"
bao_addr="${BAO_ADDR:-http://192.168.42.9:8200}"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/bao-ssh-cert.XXXXXX")"
cleanup() {
  rm -rf "$tmp"
}
trap cleanup EXIT
umask 077

ssh-keygen -q -t ed25519 -N '' -f "$tmp/id"

payload="$(jq -cn --arg role_id "$BAO_ROLE_ID" --arg secret_id "$BAO_SECRET_ID" \
  '{role_id: $role_id, secret_id: $secret_id}')"
login_response="$(printf '%s' "$payload" | curl -fsS --max-time 10 \
  -H 'Content-Type: application/json' \
  --data-binary @- \
  "$bao_addr/v1/auth/approle/login")"
unset payload

token="$(jq -er '.auth.client_token' <<<"$login_response")"
unset login_response

sign_response="$(BAO_ADDR="$bao_addr" BAO_TOKEN="$token" \
  bao write -format=json "ssh/sign/$role" "public_key=@$tmp/id.pub")"
unset token

cert="$(jq -er '.data.signed_key' <<<"$sign_response")"
unset sign_response
printf '%s\n' "$cert" >"$tmp/id-cert.pub"
unset cert
chmod 600 "$tmp/id-cert.pub"

ssh_opts=(
  -o IdentitiesOnly=yes
  -o PasswordAuthentication=no
  -o KbdInteractiveAuthentication=no
  -o "CertificateFile=$tmp/id-cert.pub"
  -o "IdentityFile=$tmp/id"
)
if [[ -n "${SSH_PORT:-}" ]]; then
  ssh_opts+=(-p "$SSH_PORT")
fi

# The remote command arguments are intentionally expanded on the client side.
# shellcheck disable=SC2029
ssh "${ssh_opts[@]}" "$target" "$@"
