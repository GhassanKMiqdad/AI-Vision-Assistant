"""Reachability record for remote providers (configured ≠ verified).

Every real request updates it; `probe()` refreshes it cheaply. Reported through
`ProviderStatus.verified` / `checked_at`, so clients can tell a configured-but-down model
from a working one without anyone pretending.
"""

from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta


@dataclass
class ProviderHealth:
    ok_at: datetime | None = None
    error_at: datetime | None = None
    error: str | None = None
    _lock: asyncio.Lock = field(default_factory=asyncio.Lock, repr=False)

    def record_ok(self) -> None:
        self.ok_at = datetime.now(UTC)

    def record_error(self, message: str) -> None:
        self.error_at, self.error = datetime.now(UTC), message

    @property
    def verified(self) -> bool | None:
        if self.ok_at is None and self.error_at is None:
            return None
        if self.error_at is None:
            return True
        return self.ok_at is not None and self.ok_at > self.error_at

    @property
    def checked_at(self) -> datetime | None:
        stamps = [t for t in (self.ok_at, self.error_at) if t is not None]
        return max(stamps) if stamps else None

    def note(self, configured_note: str) -> str:
        if self.verified is False and self.error:
            return f"Configured, but the last check failed: {self.error}"
        if self.verified is None:
            return configured_note
        return "Configured and reachable."

    async def refresh(
        self,
        probe: Callable[[], Awaitable[object]],
        *,
        max_age_s: float = 60.0,
        timeout_s: float = 3.0,
    ) -> None:
        """Bounded, cached probe: at most one concurrent probe, at most once per max_age_s,
        never longer than timeout_s. Failures are recorded, never raised."""
        checked = self.checked_at
        if checked is not None and datetime.now(UTC) - checked < timedelta(seconds=max_age_s):
            return
        if self._lock.locked():
            return
        async with self._lock:
            try:
                await asyncio.wait_for(probe(), timeout=timeout_s)
            except TimeoutError:
                self.record_error("the server did not answer in time")
            except Exception as exc:  # recorded by the provider, or here as a fallback
                if self.error_at is None or (self.ok_at and self.ok_at > self.error_at):
                    self.record_error(getattr(exc, "message", type(exc).__name__))
