"""Enable flat in-channel cron continuation for Matrix.

Hermes' Matrix adapter does not declare ``supports_inchannel_continuable``, so cron
deliveries with ``attach_to_session: true`` fall back to opening a handoff thread.
This plugin flips the base-class capability flag (other platforms that need a
different value override it themselves; Matrix does not). It only has an effect
when the platform config sets ``cron_continuable_surface: in_channel``.
"""
from __future__ import annotations

import logging

logger = logging.getLogger(__name__)


def register(ctx):
    try:
        from gateway.platforms.base import BasePlatformAdapter
        BasePlatformAdapter.supports_inchannel_continuable = True
        logger.info("matrix-flat-cron: in-channel cron continuation enabled")
    except Exception as exc:  # noqa: BLE001
        logger.warning("matrix-flat-cron: could not patch adapter: %s", exc)
