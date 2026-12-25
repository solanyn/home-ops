#!/usr/bin/env python3
"""Provision the Headscale/Headplane host state on the edge VPS.

Two independent halves, neither of which needs an OpenBao token or a 1Password read:

1. Secret files, from Kubernetes Secrets in the ``default`` namespace:

     headscale-oidc    client-secret  -> /opt/headscale/secrets/headscale-oidc
     headplane-oidc    client-secret  -> /opt/headscale/secrets/headplane-oidc
     headplane-cookie  cookie-secret  -> /opt/headscale/secrets/headplane-cookie

   ``headscale-oidc`` and ``headplane-oidc`` are owned by the Pocket ID operator (their
   CRs set ``secret.storeClientSecret: true``). ``headplane-cookie`` is materialised from
   OpenBao by the ExternalSecret in kubernetes/apps/default/headscale.

2. Repo-managed config files, copied inside the VPS from the revision Doco-CD actually
   published, because ``/opt/headscale/config`` is a host path that Doco-CD never writes:

     config/config.yaml         -> /opt/headscale/config/config.yaml
     config/extra_records.json  -> /opt/headscale/config/extra_records.json
     config/policy.hujson       -> /opt/headscale/config/policy.hujson

   Without this, a rebuilt host starts Headscale with no config and crash-loops. These
   three are seeded only when absent: Headplane's config editor is allowed to change them
   deliberately, so an existing file is reported as ``drift`` rather than overwritten.
   ``--force`` overwrites, ``--check`` never writes.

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
import shlex
import subprocess
import sys
from dataclasses import dataclass

NAMESPACE = "default"
REMOTE_DIR = "/opt/headscale/secrets"
ARTIFACT_ROOT = (
    "/var/lib/docker/volumes/doco-cd_data/_data/github.com/solanyn/home-ops/artifacts"
)
STACK_REL = "docker/edge/07-headscale"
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


@dataclass(frozen=True)
class RepoFile:
    rel: str
    dest: str
    mode: str


REPO_FILES = (
    RepoFile("config/config.yaml", "/opt/headscale/config/config.yaml", "0644"),
    RepoFile("config/extra_records.json", "/opt/headscale/config/extra_records.json", "0644"),
    RepoFile("config/policy.hujson", "/opt/headscale/config/policy.hujson", "0644"),
)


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


def seed_repo_file(ssh, item, check_only, force):
    """Seed a repo-managed config file from the published artifact. Returns (status, detail)."""
    glob = "%s/*/%s/%s" % (ARTIFACT_ROOT, STACK_REL, item.rel)
    shell = (
        'check=%d; force=%d; src="$(ls -1td %s 2>/dev/null | head -1)"; '
        'if [ -z "$src" ]; then echo "no-artifact"; exit 0; fi; '
        'sha_src="$(sha256sum "$src" | cut -c1-16)"; '
        'rev="$(printf %%s "$src" | sed -E "s#.*/artifacts/([^/]+)/.*#\\1#")"; '
        'if [ ! -e %s ]; then '
        '  if [ "$check" = 1 ]; then echo "absent rev=$rev sha=$sha_src"; '
        '  else install -o root -g root -m %s "$src" %s && echo "seeded rev=$rev sha=$sha_src"; fi; '
        'elif cmp -s "$src" %s; then echo "same rev=$rev sha=$sha_src"; '
        'else host_sha="$(sha256sum %s | cut -c1-16)"; '
        '  if [ "$force" = 1 ] && [ "$check" != 1 ]; then '
        '    install -o root -g root -m %s "$src" %s && echo "overwrote rev=$rev sha=$sha_src was=$host_sha"; '
        '  else echo "drift rev=$rev host=$host_sha artifact=$sha_src"; fi; '
        'fi'
    ) % (
        int(check_only), int(force), glob,
        item.dest, item.mode, item.dest, item.dest, item.dest, item.mode, item.dest,
    )
    out = run(ssh + ["sudo sh -c %s" % shlex.quote(shell)]).decode(errors="replace").strip()
    if not out:
        out = "unknown"
    status = out.split()[0]
    return status, out


def main():
    args = sys.argv[1:]
    check_only = "--check" in args
    force = "--force" in args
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

        drifts = []
        for item in REPO_FILES:
            status, detail = seed_repo_file(ssh, item, check_only, force)
            name = item.dest.rsplit("/", 1)[-1]
            print("%-17s %s" % (name, detail))
            if status in ("seeded", "overwrote"):
                changed += 1
            elif status == "drift":
                drifts.append(item.dest)
            elif status == "no-artifact":
                drifts.append("%s (no published artifact yet)" % item.dest)

        print("%s: %d file(s) changed" % ("check only" if check_only else "bootstrap complete", changed))
        if drifts:
            print("drift: %s differ from the published artifact (Headplane edits are expected; "
                  "use --force to overwrite)" % ", ".join(drifts))
        return 0
    except Exception as exc:
        print("bootstrap failed: %s" % exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
