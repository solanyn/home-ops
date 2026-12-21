#!/usr/bin/env bash
set -euo pipefail
umask 077
install -d -o root -g root -m 0700 /opt/headscale/secrets
printf '%s' "${HEADPLANE_COOKIE_SECRET:?required}" > /opt/headscale/secrets/headplane-cookie
chown root:root /opt/headscale/secrets/headplane-cookie
chmod 0600 /opt/headscale/secrets/headplane-cookie
printf '%s' "${HEADSCALE_OIDC_CLIENT_SECRET:?required}" > /opt/headscale/secrets/headscale-oidc
chown root:root /opt/headscale/secrets/headscale-oidc
chmod 0600 /opt/headscale/secrets/headscale-oidc
printf '%s' "${HEADSCALE_API_KEY:?required}" > /opt/headscale/secrets/headscale-api-key
chown root:root /opt/headscale/secrets/headscale-api-key
chmod 0600 /opt/headscale/secrets/headscale-api-key
