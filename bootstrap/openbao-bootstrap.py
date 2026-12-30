#!/usr/bin/env python3
"""Configure OpenBao's JWT auth and the OpenTofu bootstrap identity (idempotent).

Creates the JWT auth method, loads the cluster's service-account signing keys,
and creates the scoped `tofu-openbao` policy and JWT role used by tofu-controller.
The KV mount, application policies and application JWT roles are managed by
OpenTofu in `opentofu/openbao/`.

Why JWT and not Kubernetes auth: OpenBao runs on the NAS and cannot reach the
cluster API server, so it cannot perform a TokenReview. Instead it validates
cluster tokens locally against a static copy of the service-account signing
keys (JWKS), loaded here. There is no long-lived bootstrap credential in the
cluster and no callback from OpenBao to the API server.

Because those keys are static, THIS IS THE THING TO RE-RUN IF ESO OR TOFU AUTH
BREAKS after a cluster service-account signing key rotation:

    kubectl get --raw /openid/v1/jwks > jwks.json
    python3 bootstrap/openbao-bootstrap.py --jwks jwks.json

JWKS keys are merged rather than replaced, so re-running is always safe. Every
run verifies its own result and fails loudly if the state does not match.

Secrets: the token comes from 1Password via `op read` (--token-ref) and is never
printed. Only public JWKS material is written to OpenBao.
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import pathlib
import subprocess
import sys
import urllib.error
import urllib.request

DEFAULT_ADDR = "https://bao.goyangi.io"
DEFAULT_OP_TOKEN = "op://kubernetes/openbao/OPENBAO_ROOT_TOKEN"

TOFU_SUBJECT = "system:serviceaccount:flux-system:tf-runner"
TOFU_AUDIENCE = "openbao"
TOFU_POLICY = "tofu-openbao"
TOFU_ROLE = "tofu-openbao"
TOFU_TTL = "1h"
TOFU_MAX_TTL = "2h"

# Pre-existing flat KV entries that ESO PushSecret is allowed to merge into.
# ESO writes `custom_metadata: {managed-by: external-secrets}` only on entries it
# changes, and refuses to touch an existing entry without that label, so it has
# to be established here once. Entries ESO creates itself get the label on first
# push and do not need to be listed while absent.
ESO_MANAGED_ENTRIES = (
    "audiobookshelf",
    "autobrr",
    "bazarr",
    "bindery",
    "continuwuity",
    "floppy",
    "flux",
    "forgejo",
    "grafana",
    "grimmory",
    "headlamp",
    "headplane",
    "headscale",
    "immich",
    "kavita",
    "lidarr",
    "litellm",
    "norish",
    "prowlarr",
    "qui",
    "radarr",
    "recyclarr",
    "romarr",
    "romm",
    "rustical",
    "sabnzbd",
    "silo",
    "sonarr",
    "sportarr",
    "suwayomi",
)

# OpenTofu owns declarative OpenBao configuration (KV mount tuning, app policies
# and app JWT roles). Keep this bootstrap identity narrow: no secret data paths
# and no delete capability, so a bad Git change cannot detach the KV mount.
TOFU_POLICY_HCL = """# OpenTofu controller: manage OpenBao configuration, not secret values
path "sys/mounts" {
  capabilities = ["read"]
}
path "sys/mounts/kv" {
  capabilities = ["read", "create", "update", "sudo"]
}
path "sys/mounts/kv/tune" {
  capabilities = ["read", "update"]
}
path "sys/mounts/ssh" {
  capabilities = ["read", "create", "update", "sudo"]
}
path "sys/mounts/ssh/tune" {
  capabilities = ["read", "update"]
}
path "kv/config" {
  capabilities = ["read", "create", "update"]
}
path "sys/auth" {
  capabilities = ["read"]
}
path "sys/mounts/auth" {
  capabilities = ["read"]
}
path "sys/mounts/auth/*" {
  capabilities = ["read"]
}
path "sys/auth/approle" {
  capabilities = ["read", "create", "update", "sudo"]
}
path "sys/auth/approle/tune" {
  capabilities = ["read", "update"]
}
path "sys/auth/jwt-github" {
  capabilities = ["read", "create", "update", "sudo"]
}
path "sys/auth/jwt-github/tune" {
  capabilities = ["read", "update"]
}
path "auth/jwt-github/config" {
  capabilities = ["read", "create", "update"]
}
path "auth/jwt-github/role" {
  capabilities = ["list"]
}
path "auth/jwt-github/role/*" {
  capabilities = ["read", "list", "create", "update"]
}
path "auth/approle/role" {
  capabilities = ["list"]
}
path "auth/approle/role/*" {
  capabilities = ["read", "list", "create", "update"]
}
path "ssh/roles" {
  capabilities = ["list"]
}
path "ssh/roles/*" {
  capabilities = ["read", "create", "update"]
}
path "sys/policies/acl" {
  capabilities = ["read", "list"]
}
path "sys/policies/acl/*" {
  capabilities = ["read", "create", "update"]
}
path "auth/jwt/config" {
  capabilities = ["read"]
}
path "auth/jwt/role/*" {
  capabilities = ["read", "list", "create", "update"]
}
path "sys/audit" {
  capabilities = ["read"]
}
path "sys/audit/*" {
  capabilities = ["read", "create", "update", "sudo"]
}
"""


class BaoError(RuntimeError):
    pass


class Bao:
    def __init__(self, addr: str, token: str) -> None:
        self.addr, self.token = addr.rstrip("/"), token

    def _req(self, method: str, path: str, data: dict | None = None):
        body = json.dumps(data).encode() if data is not None else None
        req = urllib.request.Request(
            f"{self.addr}/v1/{path}",
            data=body,
            method=method,
            headers={"X-Vault-Token": self.token, "Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            raise BaoError(f"{method} {path}: HTTP {e.code}: "
                           f"{e.read().decode(errors='replace')[:200]}") from None
        except urllib.error.URLError as e:
            raise BaoError(f"{method} {path}: {e.reason}") from None
        return json.loads(raw) if raw else {}

    def read(self, path: str):
        return self._req("GET", path)

    def write(self, path: str, data: dict):
        return self._req("PUT", path, data)

    def has_mount(self, name: str) -> bool:
        mounts = (self.read("sys/mounts") or {}).get("data", {})
        return f"{name}/" in mounts

    def has_auth(self, name: str) -> bool:
        auths = (self.read("sys/auth") or {}).get("data", {})
        return f"{name}/" in auths


def read_token(ref: str | None = None) -> str:
    """Resolve the OpenBao token from 1Password, never echoing it.

    Workstation use only: this script is run by hand from the trusted host, so
    the token comes straight from `op`. When no interactive 1Password session
    exists (e.g. over ssh), fall back to the service-account token file
    (`OP_TOKEN_FILE`, default `~/.op-token`).
    """
    if not ref:
        raise SystemExit("ERROR: --token-ref is required")
    env = dict(os.environ)
    if not env.get("OP_SERVICE_ACCOUNT_TOKEN"):
        token_file = pathlib.Path(env.get("OP_TOKEN_FILE", "~/.op-token")).expanduser()
        if token_file.is_file():
            env["OP_SERVICE_ACCOUNT_TOKEN"] = token_file.read_text().strip()
    res = subprocess.run(["op", "read", ref], capture_output=True, text=True, env=env)
    if res.returncode != 0 or not res.stdout.strip():
        raise SystemExit(f"ERROR: cannot read {ref}: {res.stderr.strip()[:160]}")
    return res.stdout.strip()


def jwks_to_pems(jwks: dict) -> list[str]:
    """Convert RFC 7517 RSA keys to PEM SubjectPublicKeyInfo.

    OpenBao takes PEM validation keys, while the cluster publishes a JWKS, so
    the RSA modulus/exponent are re-encoded as DER SPKI here. stdlib only.
    """
    def b64u(value: str) -> bytes:
        return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))

    def tlv(tag: int, value: bytes) -> bytes:
        n = len(value)
        if n < 128:
            length = bytes([n])
        else:
            lb = n.to_bytes((n.bit_length() + 7) // 8, "big")
            length = bytes([0x80 | len(lb)]) + lb
        return bytes([tag]) + length + value

    def integer(raw: bytes) -> bytes:
        raw = raw.lstrip(b"\x00") or b"\x00"
        return tlv(0x02, b"\x00" + raw if raw[0] & 0x80 else raw)

    pems = []
    for key in jwks.get("keys", []):
        if key.get("kty") != "RSA":
            print(f"    skipping non-RSA key {key.get('kid')}")
            continue
        rsa = tlv(0x30, integer(b64u(key["n"])) + integer(b64u(key["e"])))
        # OID 1.2.840.113549.1.1.1 (rsaEncryption) + NULL parameters
        algid = tlv(0x30, bytes.fromhex("06092a864886f70d010101") + b"\x05\x00")
        spki = tlv(0x30, algid + tlv(0x03, b"\x00" + rsa))
        encoded = base64.b64encode(spki).decode()
        lines = "\n".join(encoded[i:i + 64] for i in range(0, len(encoded), 64))
        pems.append(f"-----BEGIN PUBLIC KEY-----\n{lines}\n-----END PUBLIC KEY-----\n")
    if not pems:
        raise SystemExit("ERROR: no RSA keys found in the supplied JWKS")
    return pems


def eso_managed_state(bao: Bao, entry: str) -> str:
    """Return 'tagged', 'untagged' or 'missing' for a KV entry's ESO label."""
    meta = (bao.read(f"kv/metadata/{entry}") or {}).get("data")
    if not meta:
        return "missing"
    if (meta.get("custom_metadata") or {}).get("managed-by") == "external-secrets":
        return "tagged"
    return "untagged"


def check(bao: Bao, pems: list[str], replace: bool = False) -> bool:
    """Return True when everything is already in the desired state."""
    ok = True
    if not bao.has_auth("jwt"):
        print("  drift: jwt auth method missing")
        ok = False

    policy = (bao.read(f"sys/policies/acl/{TOFU_POLICY}") or {}).get("data", {}).get("policy")
    if not policy:
        print(f"  drift: bootstrap policy '{TOFU_POLICY}' missing")
        ok = False
    elif policy.strip() != TOFU_POLICY_HCL.strip():
        print(f"  drift: bootstrap policy '{TOFU_POLICY}' content differs")
        ok = False

    role = (bao.read(f"auth/jwt/role/{TOFU_ROLE}") or {}).get("data", {})
    if not role:
        print(f"  drift: jwt role '{TOFU_ROLE}' missing")
        ok = False
    else:
        if role.get("bound_subject") != TOFU_SUBJECT:
            print(f"  drift: {TOFU_ROLE} bound_subject={role.get('bound_subject')!r}")
            ok = False
        if role.get("bound_audiences") != [TOFU_AUDIENCE]:
            print(f"  drift: {TOFU_ROLE} bound_audiences={role.get('bound_audiences')!r}")
            ok = False
        if role.get("token_policies") != [TOFU_POLICY]:
            print(f"  drift: {TOFU_ROLE} token_policies={role.get('token_policies')!r}")
            ok = False

    cfg = (bao.read("auth/jwt/config") or {}).get("data", {})
    configured = cfg.get("jwt_validation_pubkeys") or []
    if not configured:
        print("  drift: no jwt validation keys configured")
        ok = False
    else:
        have = {k.strip() for k in configured}
        want = {k.strip() for k in pems}
        if replace and have != want:
            print("  drift: jwt validation keys differ from the supplied JWKS")
            ok = False
        elif not replace and not want.issubset(have):
            print("  drift: supplied JWKS keys are not all trusted yet")
            ok = False

    for entry in ESO_MANAGED_ENTRIES:
        if eso_managed_state(bao, entry) == "untagged":
            print(f"  drift: kv/{entry} missing custom_metadata managed-by=external-secrets")
            ok = False
    return ok


def apply(bao: Bao, pems: list[str], replace: bool = False) -> None:
    if not bao.has_auth("jwt"):
        bao.write("sys/auth/jwt", {"type": "jwt"})
        print("jwt auth method enabled")
    else:
        print("jwt auth method present")

    # Merged, not replaced: a stale committed JWKS must never be able to
    # remove the key ESO or OpenTofu is currently authenticating with. Use
    # --replace for a deliberate rotation after confirming the new keys work.
    cfg = (bao.read("auth/jwt/config") or {}).get("data", {})
    existing = cfg.get("jwt_validation_pubkeys") or []
    if replace:
        merged = pems
    else:
        seen = {k.strip() for k in existing}
        merged = list(existing) + [p for p in pems if p.strip() not in seen]
    bao.write("auth/jwt/config", {
        "jwt_validation_pubkeys": merged,
        "jwt_supported_algs": ["RS256"],
    })
    added = len(merged) - len(existing)
    print(f"jwt validation keys: {len(merged)} total"
          f" ({'replaced' if replace else f'{max(added, 0)} added, 0 removed'})")

    bao.write(f"sys/policies/acl/{TOFU_POLICY}", {"policy": TOFU_POLICY_HCL})
    print(f"policy '{TOFU_POLICY}' written")

    bao.write(f"auth/jwt/role/{TOFU_ROLE}", {
        "role_type": "jwt",
        "bound_audiences": [TOFU_AUDIENCE],
        "bound_subject": TOFU_SUBJECT,
        "user_claim": "sub",
        "token_policies": [TOFU_POLICY],
        "token_ttl": TOFU_TTL,
        "token_max_ttl": TOFU_MAX_TTL,
    })
    print(f"jwt role '{TOFU_ROLE}' written "
          f"(sub={TOFU_SUBJECT}, aud={TOFU_AUDIENCE}, ttl={TOFU_TTL})")

    # ESO PushSecret will only update a KV entry whose metadata says ESO manages
    # it. Tag the pre-existing entries once; existing entries with no data are
    # skipped (ESO creates those itself and stamps the label).
    tagged = 0
    for entry in ESO_MANAGED_ENTRIES:
        if eso_managed_state(bao, entry) != "untagged":
            continue
        bao.write(f"kv/metadata/{entry}", {"custom_metadata": {"managed-by": "external-secrets"}})
        tagged += 1
    print(f"eso-managed kv entries: {tagged} tagged of {len(ESO_MANAGED_ENTRIES)} candidates")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--addr", default=DEFAULT_ADDR, help=f"OpenBao address (default {DEFAULT_ADDR})")
    ap.add_argument("--jwks", help="cluster service-account JWKS JSON file; omit to run "
                                   "`kubectl get --raw /openid/v1/jwks` directly")
    ap.add_argument("--token-ref", default=DEFAULT_OP_TOKEN,
                    help="1Password reference for a token with policy-write access")
    ap.add_argument("--replace", action="store_true",
                    help="replace trusted JWKS keys instead of merging (deliberate rotation)")
    args = ap.parse_args()

    # Read the cluster's signing keys fresh by default, like jfroy/etincelle:
    # a committed copy silently goes stale when the signing key rotates.
    if args.jwks:
        with open(args.jwks) as fh:
            jwks = json.load(fh)
    else:
        try:
            raw = subprocess.run(["kubectl", "get", "--raw", "/openid/v1/jwks"],
                                 capture_output=True, text=True, check=True).stdout
        except (FileNotFoundError, subprocess.CalledProcessError) as exc:
            raise SystemExit(f"ERROR: cannot read the cluster JWKS via kubectl "
                             f"({exc}); pass --jwks with a saved file instead") from None
        jwks = json.loads(raw)
    pems = jwks_to_pems(jwks)

    token = read_token(args.token_ref)
    bao = Bao(args.addr, token)

    # /sys/health is unauthenticated; it tells us whether the instance is usable.
    health = json.loads(
        urllib.request.urlopen(f"{args.addr}/v1/sys/health", timeout=15).read().decode() or "{}"
    )
    if health.get("sealed") or not health.get("initialized"):
        raise SystemExit(f"ERROR: OpenBao not ready (sealed={health.get('sealed')}, "
                         f"initialized={health.get('initialized')})")

    print(f"OpenBao {args.addr}: initialized, unsealed")
    apply(bao, pems, replace=args.replace)
    print("verifying...")
    if not check(bao, pems, replace=args.replace):
        raise SystemExit("ERROR: state does not match after apply")
    print("done: in sync")


if __name__ == "__main__":
    try:
        main()
    except BaoError as exc:
        raise SystemExit(f"ERROR: {exc}") from None
