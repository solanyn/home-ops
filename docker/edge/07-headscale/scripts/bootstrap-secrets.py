#!/usr/bin/env python3
"""Install the Headscale/Headplane host secrets on the edge VPS from cluster Secrets.

Every value comes from a Kubernetes Secret in the ``default`` namespace, so the only
credential this needs is kubectl access to the cluster -- no OpenBao token and no
1Password read:

  headscale-oidc    client-secret  -> /opt/headscale/secrets/headscale-oidc
  headplane-oidc    client-secret  -> /opt/headscale/secrets/headplane-oidc
  headplane-cookie  cookie-secret  -> /opt/headscale/secrets/headplane-cookie

``headscale-oidc`` and ``headplane-oidc`` are owned by the Pocket ID operator (their
CRs set ``secret.storeClientSecret: true``). ``headplane-cookie`` is materialised from
OpenBao by the ExternalSecret in kubernetes/apps/default/headscale.

The Headscale API key is deliberately not sourced here: Headscale generates it, it
lives in the Headscale database, and it is already installed on the host. This script
reports on that file but never rewrites it -- see docs/headplane-headscale-key-procedure.md.

Idempotent: a file whose bytes already match is left untouched. Values are streamed
over ssh on stdin, never placed in argv, never echoed, and never written to a local
temporary file. Only lengths and sha256 prefixes are reported.
"""
from __future__ import annotations

import base64
import hashlib
import os
import re
import subprocess
import sys
from dataclasses import dataclass

NAMESPACE = "default"
REMOTE_DIR = "/opt/headscale/secrets"
CLIENT_SECRET_RE = re.compile(rb"[A-Za-z0-9_\-]{16,}\Z")
COOKIE_SECRET_RE = re.compile(rb"[A-Za-z0-9_\-]{32}\Z")


@dataclass(frozen=True)
class Material:
    dest: str
    secret: str
    key: str
    pattern: re.Pattern


MATERIALS = (
    Material("headscale-oidc", "headscale-oidc", "client-secret", CLIENT_SECRET_RE),
    Material("headplane-oidc", "headplane-oidc", "client-secret", CLIENT_SECRET_RE),
    Material("headplane-cookie", "headplane-cookie", "cookie-secret", COOKIE_SECRET_RE),
)
API_KEY_DEST = "headscale-api-key"


def run(argv, stdin=None):
    result = subprocess.run(argv, input=stdin, capture_output=True, check=False)
    if result.returncode:
        detail = result.stderr.decode(errors="replace").strip().splitlines()
        raise RuntimeError("%s failed (exit %d): %s" % (argv[0], result.returncode, detail[-1] if detail else ""))
    return result.stdout


def sha256(data):
    return hashlib.sha256(data).hexdigest()[:16]


def ssh_target():
    host = os.environ.get("EDGE_HOST", "139.99.135.40")
    user = os.environ.get("EDGE_USER", "ubuntu")
    port = os.environ.get("EDGE_PORT", "22222")
    key = os.path.expanduser(os.environ.get("EDGE_KEY", "~/.ssh/edge_ssh"))
    return [
        "ssh", "-p", port, "-i", key, "-o", "IdentitiesOnly=yes",
        "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
        "%s@%s" % (user, host),
    ]


def kubectl_secret(name, key):
    encoded = run([
        "kubectl", "get", "secret", name, "-n", NAMESPACE,
        "-o", "jsonpath={.data.%s}" % key,
    ]).strip()
    if not encoded:
        raise RuntimeError("Secret %s/%s has no key %s (is the ExternalSecret synced?)" % (NAMESPACE, name, key))
    try:
        return base64.b64decode(encoded, validate=True)
    except Exception as exc:
        raise RuntimeError("Secret %s/%s key %s is not valid base64: %s" % (NAMESPACE, name, key, exc)) from None


def remote_read(ssh, path):
    result = subprocess.run(ssh + ["sudo cat %s" % path], capture_output=True, check=False)
    if result.returncode:
        return None
    return result.stdout


def install(ssh, dest, payload):
    path = "%s/%s" % (REMOTE_DIR, dest)
    command = (
        'sudo sh -c \'umask 077; tmp="%s.tmp.$$"; cat > "$tmp" && chown root:root "$tmp" '
        '&& chmod 0600 "$tmp" && mv -f "$tmp" %s\'' % (path, path)
    )
    run(ssh + [command], stdin=payload)
    if remote_read(ssh, path) != payload:
        raise RuntimeError("verification failed for %s: remote bytes do not match" % path)


def main():
    check_only = "--check" in sys.argv[1:]
    ssh = ssh_target()
    try:
        run(ssh + ["sudo install -d -o root -g root -m 0700 %s" % REMOTE_DIR])
        changed = 0
        for material in MATERIALS:
            payload = kubectl_secret(material.secret, material.key)
            if not material.pattern.fullmatch(payload):
                raise RuntimeError(
                    "%s/%s key %s does not look like the expected %s value (%d bytes); refusing to install"
                    % (NAMESPACE, material.secret, material.key, material.dest, len(payload))
                )
            current = remote_read(ssh, "%s/%s" % (REMOTE_DIR, material.dest))
            was = "absent" if current is None else "%d bytes sha256=%s" % (len(current), sha256(current))
            if current == payload:
                print("%-17s unchanged  %3d bytes  sha256=%s" % (material.dest, len(payload), sha256(payload)))
                continue
            if check_only:
                print("%-17s WOULD UPDATE  was %s -> %d bytes sha256=%s" % (material.dest, was, len(payload), sha256(payload)))
                changed += 1
                continue
            install(ssh, material.dest, payload)
            print("%-17s installed  %3d bytes  sha256=%s  (was %s)" % (material.dest, len(payload), sha256(payload), was))
            changed += 1

        api_key = remote_read(ssh, "%s/%s" % (REMOTE_DIR, API_KEY_DEST))
        if api_key is None:
            print("%-17s MISSING    create one with: docker exec headscale headscale apikeys create --expiration 90d" % API_KEY_DEST)
        else:
            print("%-17s preserved  %3d bytes  sha256=%s  (never rewritten here)" % (API_KEY_DEST, len(api_key), sha256(api_key)))

        print("%s: %d file(s) changed" % ("check only" if check_only else "bootstrap complete", changed))
        return 0
    except Exception as exc:
        print("bootstrap failed: %s" % exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
