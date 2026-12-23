#!/usr/bin/env bash
# Entry point for the edge host-secret bootstrap. The logic lives in
# bootstrap-secrets.py: cluster Secrets -> /opt/headscale/secrets, with no OpenBao
# token and no 1Password read. Pass --check to compare without writing anything.
set -euo pipefail
set +x
umask 077
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/bootstrap-secrets.py" "$@"
