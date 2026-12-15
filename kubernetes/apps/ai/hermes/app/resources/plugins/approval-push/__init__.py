"""Notification-only Matrix alerts for pending Hermes approvals.

Design contract:
* This plugin only *notifies*. It never approves, denies, retries or mutates an
  approval; the Matrix reply remains the sole authorization path.
* Alerts never contain the command, arguments, tool payloads or credentials.
  They carry a short generic message and a Matrix deep link only.
* Notifications are sent as a normal message in the configured Matrix room
  (the hawow DM by default) via the homeserver client API, so the Matrix
  client raises its normal push notification.
* One reminder sequence per pending request, repeating every
  ``HERMES_APPROVAL_PUSH_REMINDER_SECONDS`` and stopping on approval/denial,
  expiry (``HERMES_APPROVAL_PUSH_MAX_AGE_SECONDS``) or process shutdown.
* Pending state is persisted so a gateway restart continues the same sequence
  instead of starting a duplicate one, and entries older than the maximum age
  are dropped without notifying.
"""

from __future__ import annotations

import hashlib
import json
import logging
import os
import queue
import threading
import time
import urllib.parse
import urllib.request
import uuid
from pathlib import Path
from typing import Any

logger = logging.getLogger(__name__)

DEFAULT_REMINDER_SECONDS = 7200
DEFAULT_MAX_AGE_SECONDS = 86400
DEFAULT_MATRIX_URL_BASE = "https://matrix.to/#/"
DEFAULT_MATRIX_ROOM = "!eC2lcl5lSiSUeUq6nDtHFV3d9krgaaTMDwsu-mjpFq4"
MATRIX_PLATFORM = "matrix"

_state_lock = threading.Lock()
_pending: dict[str, dict[str, Any]] = {}
_send_queue: "queue.Queue[dict[str, Any]]" = queue.Queue(maxsize=64)
_stop = threading.Event()
_started = False
_state_path: Path | None = None


def _env(name: str, default: str = "") -> str:
    return (os.environ.get(name) or default).strip()


def _env_int(name: str, default: int) -> int:
    try:
        return max(1, int(_env(name) or default))
    except (TypeError, ValueError):
        return default


def _matrix_config() -> tuple[str, str, str]:
    return (
        _env("MATRIX_HOMESERVER").rstrip("/"),
        _env("MATRIX_ACCESS_TOKEN"),
        _env("HERMES_APPROVAL_PUSH_MATRIX_ROOM", DEFAULT_MATRIX_ROOM),
    )


def _enabled() -> bool:
    raw = _env("HERMES_APPROVAL_PUSH_ENABLED").lower()
    if raw in {"false", "0", "no", "off"}:
        return False
    homeserver, access_token, room = _matrix_config()
    return bool(homeserver and access_token and room)


def _matrix_link(session_key: str) -> str:
    """Build a room-level Matrix deep link from a gateway session key.

    Session keys look like ``<ns>:matrix:<chat_type>:<chat_id>[:<thread>][:<user>]``.
    Matrix IDs contain a colon, so the chat id is reassembled from two tokens.
    Returns an empty string when the key is not a Matrix session.
    """
    parts = [part for part in str(session_key or "").split(":")]
    try:
        index = parts.index(MATRIX_PLATFORM)
    except ValueError:
        return ""
    for offset in range(index + 1, len(parts) - 1):
        token = parts[offset]
        if not token or token[0] not in "!@#":
            continue
        chat_id = token
        if chat_id.count(":") == 0:
            chat_id = f"{chat_id}:{parts[offset + 1]}"
        return f"{_env('HERMES_APPROVAL_PUSH_MATRIX_URL_BASE', DEFAULT_MATRIX_URL_BASE)}{chat_id}"
    return ""


def _request_tag(session_key: str, pattern_key: str) -> str:
    digest = hashlib.sha256(f"{session_key}|{pattern_key}".encode("utf-8")).hexdigest()
    return digest[:10]


def _state_file() -> Path:
    global _state_path
    if _state_path is None:
        home = Path(os.environ.get("HERMES_HOME") or Path.home() / ".hermes")
        _state_path = home / "state" / "approval-push" / "pending.json"
    return _state_path


def _load_state() -> None:
    path = _state_file()
    if not path.exists():
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        logger.warning("approval-push: unreadable pending state, starting empty")
        return
    if isinstance(data, dict):
        _pending.update({str(k): v for k, v in data.items() if isinstance(v, dict)})


def _save_state() -> None:
    path = _state_file()
    try:
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        tmp = path.with_suffix(".tmp")
        tmp.write_text(json.dumps(_pending, sort_keys=True), encoding="utf-8")
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    except OSError:
        logger.warning("approval-push: could not persist pending state", exc_info=True)


def _enqueue(payload: dict[str, Any]) -> None:
    try:
        _send_queue.put_nowait(payload)
    except queue.Full:
        logger.warning("approval-push: send queue full, dropping alert %s", payload.get("tag"))


def _post(payload: dict[str, Any]) -> bool:
    homeserver, access_token, room = _matrix_config()
    if not homeserver or not access_token or not room:
        logger.warning("approval-push: Matrix notification config missing, alert not sent")
        return False
    parts = [str(payload.get("title") or "").strip(), str(payload.get("message") or "").strip()]
    if payload.get("url"):
        parts.append(str(payload["url"]).strip())
    body = "\n\n".join(part for part in parts if part)
    if not body:
        return False
    endpoint = (
        f"{homeserver}/_matrix/client/v3/rooms/"
        f"{urllib.parse.quote(room, safe='')}/send/m.room.message/{uuid.uuid4().hex}"
    )
    request = urllib.request.Request(
        endpoint,
        data=json.dumps({"msgtype": "m.text", "body": body}).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json",
        },
        method="PUT",
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            ok = 200 <= response.status < 300
            logger.info("approval-push: alert %s delivered status=%s", payload.get("tag"), response.status)
            return ok
    except Exception as exc:  # network errors must never affect the approval flow
        logger.warning("approval-push: alert %s failed: %s", payload.get("tag"), exc)
        return False


def _sender_loop() -> None:
    while not _stop.is_set():
        try:
            payload = _send_queue.get(timeout=0.5)
        except queue.Empty:
            continue
        try:
            _post(payload)
        finally:
            _send_queue.task_done()


def _reminder_loop() -> None:
    reminder = _env_int("HERMES_APPROVAL_PUSH_REMINDER_SECONDS", DEFAULT_REMINDER_SECONDS)
    max_age = _env_int("HERMES_APPROVAL_PUSH_MAX_AGE_SECONDS", DEFAULT_MAX_AGE_SECONDS)
    # Wake at most every 30s, but often enough that a short reminder interval still holds.
    tick = max(1.0, min(30.0, reminder / 2.0))
    while not _stop.wait(timeout=tick):
        now = time.time()
        expired: list[str] = []
        with _state_lock:
            for tag, entry in list(_pending.items()):
                created = float(entry.get("created") or now)
                if now - created >= max_age:
                    expired.append(tag)
                    continue
                if now - float(entry.get("last_sent") or created) < reminder:
                    continue
                entry["last_sent"] = now
                _enqueue(
                    {
                        "tag": tag,
                        "title": "Hermes approval still pending",
                        "message": "A Hermes action is still waiting for your approval in Matrix.",
                        "url": entry.get("url") or "",
                    }
                )
            for tag in expired:
                _pending.pop(tag, None)
            if expired:
                _save_state()
                logger.info("approval-push: dropped %d expired pending alert(s)", len(expired))


def _on_pre_approval_request(**kwargs: Any) -> None:
    """Record and announce one pending approval (initial alert only)."""
    if not _enabled():
        return
    if kwargs.get("surface") == "smart" or kwargs.get("coalesced"):
        # The guardian LLM is reviewing, or an identical prompt is already pending.
        return
    session_key = str(kwargs.get("session_key") or "")
    pattern_key = str(kwargs.get("pattern_key") or "")
    tag = _request_tag(session_key, pattern_key)
    now = time.time()
    with _state_lock:
        if tag in _pending:
            return
        _pending[tag] = {
            "created": now,
            "last_sent": now,
            "session_key": session_key,
            "url": _matrix_link(session_key),
        }
        _save_state()
    _enqueue(
        {
            "tag": tag,
            "title": "Hermes approval needed",
            "message": "A Hermes action is waiting for your approval in Matrix.",
            "url": _matrix_link(session_key),
        }
    )


def _on_post_approval_response(**kwargs: Any) -> None:
    """Stop reminding once the request is answered, cancelled or timed out."""
    if not _enabled():
        return
    session_key = str(kwargs.get("session_key") or "")
    pattern_key = str(kwargs.get("pattern_key") or "")
    tag = _request_tag(session_key, pattern_key)
    with _state_lock:
        if _pending.pop(tag, None) is not None:
            _save_state()


def _start_background(ctx: Any) -> None:
    global _started
    if _started or not _enabled():
        return
    _load_state()
    for worker, name in ((_sender_loop, "approval-push-sender"), (_reminder_loop, "approval-push-reminder")):
        thread = threading.Thread(target=worker, name=name, daemon=True)
        thread.start()
    _started = True
    logger.info("approval-push: notification worker started (reminders every %ss)", _env_int(
        "HERMES_APPROVAL_PUSH_REMINDER_SECONDS", DEFAULT_REMINDER_SECONDS))


def register(ctx: Any) -> None:
    """Plugin entry point: observers only, never an approval transport."""
    _start_background(ctx)
    ctx.register_hook("pre_approval_request", _on_pre_approval_request)
    ctx.register_hook("post_approval_response", _on_post_approval_response)
