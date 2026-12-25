#!/bin/sh
set -u

EMAIL=${ACME_EMAIL:-andrewchen1520@gmail.com}
DOMAINS="towonel.goyangi.io bao.goyangi.io edge-doco-cd.goyangi.io edge-gatus.goyangi.io id.goyangi.io headscale.goyangi.io headplane.goyangi.io"

run_host() {
    host=$1
    attempt=1
    while [ "$attempt" -le 3 ]; do
        if /lego --accept-tos --email="$EMAIL" --domains="$host" \
            --http --http.address=:8080 --path=/data run; then
            return 0
        fi
        echo "lego: attempt $attempt failed for $host" >&2
        attempt=$((attempt + 1))
        sleep 10
    done
    return 1
}

trap 'exit 0' TERM INT
sleep "${LEGO_STARTUP_DELAY:-10}"
while true; do
    for host in $DOMAINS; do
        run_host "$host" || true
    done
    sleep "${LEGO_CHECK_INTERVAL:-43200}" &
    wait $!
done
