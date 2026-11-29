"""In-memory sliding-window rate limiter.

**Single-instance only**: counters live in process memory, so running N workers
multiplies the effective limit by N and a restart resets it. A Redis-backed
implementation of :class:`RateLimiter` (same ``hit`` signature, sorted-set per key)
is the planned adapter for multi-instance deployments.
"""

from __future__ import annotations

import math
import time
from collections import deque
from collections.abc import Callable
from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Rule:
    name: str
    limit: int
    window_seconds: float


class RateLimiter:
    """Sliding-window log. Event-loop safe: ``hit`` never awaits."""

    def __init__(
        self, *, clock: Callable[[], float] = time.monotonic, enabled: bool = True
    ) -> None:
        self._clock = clock
        self._hits: dict[str, deque[float]] = {}
        self.enabled = enabled
        self._calls = 0

    def hit(self, rule: Rule, key: str) -> int | None:
        """Record one event. Returns ``None`` if allowed, else seconds to wait."""
        if not self.enabled:
            return None
        now = self._clock()
        bucket_key = f"{rule.name}:{key}"
        window_start = now - rule.window_seconds
        q = self._hits.setdefault(bucket_key, deque())
        while q and q[0] <= window_start:
            q.popleft()
        if len(q) >= rule.limit:
            return max(1, math.ceil(q[0] + rule.window_seconds - now))
        q.append(now)
        self._calls += 1
        if self._calls % 1000 == 0:
            self._sweep(now)
        return None

    def _sweep(self, now: float) -> None:
        # Drop buckets whose newest event is older than an hour (longest window).
        for k in [k for k, q in self._hits.items() if not q or q[-1] < now - 3600]:
            del self._hits[k]

    def reset(self) -> None:
        self._hits.clear()
