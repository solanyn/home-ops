#!/usr/bin/env bash
set -euo pipefail
umask 077
install -d -o root -g root -m 0700 /opt/headscale/secrets
printf '%s' "${HEADPLANE_COOKIE_SECRET:?required}" > /opt/headscale/secrets/headplane-cookie
chown root:root /opt/headscale/secrets/headplane-cookie
chmod 0600 /opt/headscale/secrets/headplane-cookie
