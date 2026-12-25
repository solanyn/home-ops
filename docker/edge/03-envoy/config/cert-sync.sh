#!/bin/sh
set -eu

SRC=/caddy-src/caddy/certificates/acme-v02.api.letsencrypt.org-directory
DST=/certs
CHANGED=0

sync_once() {
    synced=0
    CHANGED=0
    for dir in "$SRC"/*; do
        [ -d "$dir" ] || continue
        host=$(basename "$dir")
        crt="$dir/$host.crt"
        key="$dir/$host.key"
        [ -f "$crt" ] && [ -f "$key" ] || continue
        mkdir -p "$DST/$host"
        chmod 755 "$DST/$host"
        if ! cmp -s "$crt" "$DST/$host/$host.crt" 2>/dev/null; then
            cp "$crt" "$DST/$host/$host.crt.tmp"
            chown 101:101 "$DST/$host/$host.crt.tmp"
            chmod 644 "$DST/$host/$host.crt.tmp"
            mv "$DST/$host/$host.crt.tmp" "$DST/$host/$host.crt"
            CHANGED=1
        fi
        if ! cmp -s "$key" "$DST/$host/$host.key" 2>/dev/null; then
            cp "$key" "$DST/$host/$host.key.tmp"
            chown 101:101 "$DST/$host/$host.key.tmp"
            chmod 600 "$DST/$host/$host.key.tmp"
            mv "$DST/$host/$host.key.tmp" "$DST/$host/$host.key"
            CHANGED=1
        fi
        synced=$((synced + 1))
    done
    [ "$synced" -gt 0 ]
}

sync_once
touch "$DST/.synced"
trap 'exit 0' TERM INT
while true; do
    sleep "${CERT_SYNC_INTERVAL:-300}" &
    wait $!
    if sync_once; then
        if [ "$CHANGED" -eq 1 ]; then
            wget -q -O /dev/null --post-data='' "http://${ENVOY_ADMIN:-envoy:9901}/quitquitquit" || true
        fi
    fi
done
