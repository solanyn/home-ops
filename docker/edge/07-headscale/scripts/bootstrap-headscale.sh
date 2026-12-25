#!/usr/bin/env bash
# Entry point for edge host provisioning. The logic lives in bootstrap-secrets.py:
# cluster Secrets -> /opt/headscale/secrets, plus config/config.yaml, extra_records.json and
# policy.hujson seeded from the published artifact for the host path
# Doco-CD does not write. No OpenBao token and no 1Password read.
# --check compares without writing; --force overwrites a config file that has drifted.
set -euo pipefail
set +x
umask 077
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/bootstrap-secrets.py" "$@"
