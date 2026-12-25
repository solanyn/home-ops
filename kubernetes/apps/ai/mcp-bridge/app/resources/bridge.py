#!/usr/bin/env python3
"""OIDC elevation bridge for ToolHive VirtualMCPServers.

Sits in front of OIDC-gated vMCPs, holds one short-lived Pocket ID access token
per upstream in memory, and hands the caller a login link when a tool call needs
elevation. Tokens are never refreshed: when one expires the caller has to ask
Andrew to sign in again.
"""
from __future__ import annotations

import base64
import hashlib
import html
import json
import os
import secrets
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PUBLIC_URL = os.environ["PUBLIC_URL"].rstrip("/")
ISSUER = os.environ["OIDC_ISSUER"].rstrip("/")
SCOPE = os.environ.get("OIDC_SCOPE", "openid profile email")
CACHE_DIR = os.environ.get("TOOL_CACHE", "/data")
PORT = int(os.environ.get("PORT", "8080"))
LOGIN_TTL = 600
TOOL_CACHE_LIMIT = 64

BRIDGE_TOOLS = [
    {
        "name": "request_elevation",
        "description": "Get the one-time Pocket ID login link Andrew must open to grant temporary access to this gateway's tools.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "elevation_status",
        "description": "Report whether the gateway is currently elevated and for how long.",
        "inputSchema": {"type": "object", "properties": {}},
    },
]

_oidc: dict[str, str] = {}
_oidc_lock = threading.Lock()


def oidc_metadata() -> dict[str, str]:
    with _oidc_lock:
        if not _oidc:
            req = urllib.request.Request(
                ISSUER + "/.well-known/openid-configuration",
                headers={"Accept": "application/json"},
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                meta = json.load(resp)
            _oidc["authorization_endpoint"] = meta["authorization_endpoint"]
            _oidc["token_endpoint"] = meta["token_endpoint"]
        return dict(_oidc)


def _parse(headers, body: bytes):
    if not body:
        return None
    ctype = (headers.get("Content-Type") or "") if headers else ""
    if "text/event-stream" in ctype:
        last = None
        for line in body.decode("utf-8", "replace").splitlines():
            line = line.strip()
            if not line.startswith("data:"):
                continue
            chunk = line[5:].strip()
            if not chunk:
                continue
            try:
                last = json.loads(chunk)
            except json.JSONDecodeError:
                pass
        return last
    try:
        return json.loads(body)
    except json.JSONDecodeError:
        return None


def _tool_result(text: str, error: bool = False) -> dict:
    result: dict = {"content": [{"type": "text", "text": text}]}
    if error:
        result["isError"] = True
    return result


class Instance:
    def __init__(self, spec: dict) -> None:
        self.name = spec["name"]
        self.upstream = spec["upstream"]
        self.client_id = spec["client_id"]
        self.lock = threading.Lock()
        self.access_token: str | None = None
        self.expires_at = 0.0
        self.pending: dict[str, dict] = {}
        self.upstream_session: str | None = None
        self.tools: list[dict] = self._load_tools()

    # -- cache ---------------------------------------------------------------
    def _cache_path(self) -> str:
        return os.path.join(CACHE_DIR, "tools-%s.json" % self.name)

    def _load_tools(self) -> list[dict]:
        try:
            with open(self._cache_path(), encoding="utf-8") as fh:
                data = json.load(fh)
            return data[:TOOL_CACHE_LIMIT] if isinstance(data, list) else []
        except (OSError, ValueError):
            return []

    def _save_tools(self, tools: list[dict]) -> None:
        try:
            path = self._cache_path()
            tmp = path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(tools[:TOOL_CACHE_LIMIT], fh)
            os.replace(tmp, path)
        except OSError as exc:
            print("tool cache write failed: %s" % exc, file=sys.stderr, flush=True)

    # -- elevation -----------------------------------------------------------
    def elevated(self) -> bool:
        return bool(self.access_token) and self.expires_at > time.time()

    def login_url(self) -> str:
        return "%s/%s/login" % (PUBLIC_URL, self.name)

    def start_login(self) -> str:
        meta = oidc_metadata()
        state = secrets.token_urlsafe(24)
        verifier = secrets.token_urlsafe(48)
        challenge = (
            base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest())
            .rstrip(b"=")
            .decode()
        )
        now = time.time()
        with self.lock:
            self.pending = {k: v for k, v in self.pending.items() if v["created"] > now - LOGIN_TTL}
            self.pending[state] = {"verifier": verifier, "created": now}
        params = {
            "client_id": self.client_id,
            "response_type": "code",
            "redirect_uri": "%s/%s/callback" % (PUBLIC_URL, self.name),
            "scope": SCOPE,
            "state": state,
            "code_challenge": challenge,
            "code_challenge_method": "S256",
        }
        return meta["authorization_endpoint"] + "?" + urllib.parse.urlencode(params)

    def complete_login(self, code: str, state: str) -> str:
        with self.lock:
            entry = self.pending.pop(state, None)
        if not entry:
            return "Unknown or expired login state. Start again from the chat."
        meta = oidc_metadata()
        form = urllib.parse.urlencode(
            {
                "grant_type": "authorization_code",
                "code": code,
                "redirect_uri": "%s/%s/callback" % (PUBLIC_URL, self.name),
                "client_id": self.client_id,
                "code_verifier": entry["verifier"],
            }
        ).encode()
        req = urllib.request.Request(
            meta["token_endpoint"],
            data=form,
            headers={
                "Content-Type": "application/x-www-form-urlencoded",
                "Accept": "application/json",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                tokens = json.load(resp)
        except (urllib.error.HTTPError, urllib.error.URLError, ValueError) as exc:
            return "Token exchange failed: %s" % exc
        access = tokens.get("access_token")
        if not access:
            return "Token exchange returned no access token."
        lifetime = int(tokens.get("expires_in") or 900)
        with self.lock:
            self.access_token = access
            self.expires_at = time.time() + max(lifetime - 5, 30)
            self.upstream_session = None
        return "Elevated for %d minutes." % (max(lifetime - 5, 0) // 60)

    # -- upstream ------------------------------------------------------------
    def _post(self, payload: dict, timeout: int = 60):
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
        }
        if self.access_token:
            headers["Authorization"] = "Bearer %s" % self.access_token
        if self.upstream_session:
            headers["Mcp-Session-Id"] = self.upstream_session
        req = urllib.request.Request(
            self.upstream,
            data=json.dumps(payload).encode(),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                body = resp.read()
                session = resp.headers.get("Mcp-Session-Id")
                if session:
                    self.upstream_session = session
                return resp.status, _parse(resp.headers, body)
        except urllib.error.HTTPError as exc:
            body = exc.read()
            if exc.code == 404 and self.upstream_session:
                self.upstream_session = None
            return exc.code, _parse(exc.headers, body)
        except (urllib.error.URLError, TimeoutError) as exc:
            print("upstream error: %s" % exc, file=sys.stderr, flush=True)
            return 502, None

    def _ensure_session(self) -> bool:
        if self.upstream_session:
            return True
        status, result = self._post(
            {
                "jsonrpc": "2.0",
                "id": 0,
                "method": "initialize",
                "params": {
                    "protocolVersion": "2025-06-18",
                    "capabilities": {},
                    "clientInfo": {"name": "mcp-bridge", "version": "1.0.0"},
                },
            }
        )
        if status != 200 or not isinstance(result, dict) or "result" not in result:
            self.upstream_session = None
            return False
        self._post({"jsonrpc": "2.0", "method": "notifications/initialized"})
        return True

    def list_tools(self) -> list[dict]:
        if not self.elevated() or not self._ensure_session():
            return self.tools
        status, result = self._post({"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}})
        if status == 401:
            self.access_token = None
            self.upstream_session = None
            return self.tools
        if status == 200 and isinstance(result, dict):
            payload = result.get("result")
            if isinstance(payload, dict) and isinstance(payload.get("tools"), list):
                self.tools = payload["tools"][:TOOL_CACHE_LIMIT]
                self._save_tools(self.tools)
        return self.tools

    def call_tool(self, name: str, arguments: dict) -> dict:
        if not self.elevated():
            return _tool_result(
                "Elevation required. Ask Andrew to open %s and sign in, then retry this call."
                % self.login_url(),
                error=True,
            )
        if not self._ensure_session():
            return _tool_result("Gated gateway is unreachable right now; try again shortly.", error=True)
        status, result = self._post(
            {
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": {"name": name, "arguments": arguments},
            }
        )
        if status == 401:
            self.access_token = None
            self.upstream_session = None
            return _tool_result(
                "Access expired. Ask Andrew to open %s and sign in, then retry this call."
                % self.login_url(),
                error=True,
            )
        if status == 200 and isinstance(result, dict) and isinstance(result.get("result"), dict):
            return result["result"]
        detail = status
        if isinstance(result, dict) and isinstance(result.get("error"), dict):
            detail = result["error"].get("message") or status
        return _tool_result("Gated gateway error: %s" % detail, error=True)


INSTANCES = {spec["name"]: Instance(spec) for spec in json.loads(os.environ["BRIDGE_INSTANCES"])}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))

    def _send(self, code: int, body: bytes, content_type: str = "text/plain; charset=utf-8", headers=None) -> None:
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        if body:
            self.wfile.write(body)

    def _json(self, code: int, payload, headers=None) -> None:
        self._send(code, json.dumps(payload).encode(), "application/json", headers)

    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        parts = parsed.path.strip("/").split("/")
        if parts == ["healthz"]:
            return self._send(200, b"ok\n")
        if len(parts) != 2 or parts[0] not in INSTANCES:
            return self._send(404, b"not found\n")
        inst = INSTANCES[parts[0]]
        if parts[1] == "login":
            return self._send(302, b"", headers={"Location": inst.start_login()})
        if parts[1] == "status":
            return self._json(
                200,
                {"elevated": inst.elevated(), "expires_in": max(int(inst.expires_at - time.time()), 0)},
            )
        if parts[1] == "callback":
            query = urllib.parse.parse_qs(parsed.query)
            code = (query.get("code") or [""])[0]
            state = (query.get("state") or [""])[0]
            message = inst.complete_login(code, state) if code and state else "Missing code or state."
            page = (
                "<!doctype html><meta charset=utf-8><title>MCP elevation</title>"
                "<body style=\"font:16px system-ui;padding:2rem\">"
                "<h1>MCP elevation</h1><p>%s</p>"
                "<p>You can close this page and return to the chat.</p>" % html.escape(message)
            )
            return self._send(200, page.encode(), "text/html; charset=utf-8")
        return self._send(404, b"not found\n")

    def do_POST(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        parts = parsed.path.strip("/").split("/")
        if len(parts) != 2 or parts[0] not in INSTANCES or parts[1] != "mcp":
            return self._send(404, b"not found\n")
        inst = INSTANCES[parts[0]]
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        try:
            message = json.loads(body or b"{}")
        except json.JSONDecodeError:
            return self._json(400, {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "parse error"}})
        if message.get("id") is None:
            self.send_response(202)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        method = message.get("method")
        params = message.get("params") or {}
        if method == "initialize":
            result = {
                "protocolVersion": params.get("protocolVersion") or "2025-06-18",
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {"name": "mcp-bridge-%s" % inst.name, "version": "1.0.0"},
            }
        elif method == "ping":
            result = {}
        elif method == "tools/list":
            result = {"tools": BRIDGE_TOOLS + inst.list_tools()}
        elif method == "tools/call":
            name = params.get("name") or ""
            arguments = params.get("arguments") or {}
            if name == "request_elevation":
                result = _tool_result(
                    "Open %s and sign in with your passkey, then retry the gated tool. The link is valid for %d minutes."
                    % (inst.login_url(), LOGIN_TTL // 60)
                )
            elif name == "elevation_status":
                if inst.elevated():
                    result = _tool_result(
                        "Elevated for %d more seconds." % max(int(inst.expires_at - time.time()), 0)
                    )
                else:
                    result = _tool_result("Not elevated. Call request_elevation for a login link.")
            else:
                result = inst.call_tool(name, arguments)
        else:
            return self._json(
                200,
                {"jsonrpc": "2.0", "id": message["id"], "error": {"code": -32601, "message": "method not supported: %s" % method}},
            )
        session = self.headers.get("Mcp-Session-Id") or secrets.token_hex(8)
        self._json(200, {"jsonrpc": "2.0", "id": message["id"], "result": result}, headers={"Mcp-Session-Id": session})


def main() -> None:
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print("mcp-bridge listening on :%d for %s" % (PORT, ", ".join(sorted(INSTANCES))), flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
