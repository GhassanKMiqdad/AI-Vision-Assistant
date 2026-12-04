"""Durable file cleanup (R06): outbox rows + idempotent retries.

Flow for any deletion of user content:
  1. delete DB rows AND `enqueue()` a cleanup job in the same transaction; commit;
  2. `attempt()` the job immediately (best effort);
  3. on failure the job stays, with exponential backoff; `run_pending()` retries it from
     the background sweeper and at every start-up (crash recovery).
"""

from __future__ import annotations

import asyncio
import logging
from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from ava_api.db import models as m
from ava_api.storage.base import Storage

log = logging.getLogger("ava_api.cleanup")

MAX_BACKOFF = timedelta(hours=1)


def _backoff(attempts: int) -> timedelta:
    return min(timedelta(seconds=30 * (2 ** max(0, attempts - 1))), MAX_BACKOFF)


def enqueue(db: AsyncSession, prefix: str, reason: str) -> m.StorageCleanup:
    job = m.StorageCleanup(
        prefix=prefix, reason=reason, attempts=0, next_attempt_at=datetime.now(UTC)
    )
    db.add(job)
    return job


async def attempt(db: AsyncSession, storage: Storage, job: m.StorageCleanup) -> bool:
    """Try one job; commit the outcome. Returns True when the files are gone."""
    try:
        removed = await storage.delete_prefix(job.prefix)
    except Exception as exc:
        job.attempts += 1
        job.last_error = type(exc).__name__[:200]
        job.next_attempt_at = datetime.now(UTC) + _backoff(job.attempts)
        await db.commit()
        log.warning(
            "storage_cleanup_retry_scheduled",
            extra={"job_id": str(job.id), "attempts": job.attempts, "reason": job.reason},
        )
        return False
    await db.delete(job)
    await db.commit()
    log.info("storage_cleanup_done", extra={"reason": job.reason, "files_removed": removed})
    return True


async def run_pending(
    sessionmaker: async_sessionmaker[AsyncSession], storage: Storage, *, limit: int = 100
) -> tuple[int, int]:
    """Process due jobs. Returns (done, still_pending_among_processed)."""
    done = failed = 0
    async with sessionmaker() as db:
        jobs = (
            await db.execute(
                select(m.StorageCleanup)
                .where(m.StorageCleanup.next_attempt_at <= datetime.now(UTC))
                .order_by(m.StorageCleanup.next_attempt_at)
                .limit(limit)
            )
        ).scalars()
        for job in list(jobs):
            if await attempt(db, storage, job):
                done += 1
            else:
                failed += 1
    return done, failed


async def sweeper(
    sessionmaker: async_sessionmaker[AsyncSession], storage: Storage, interval_s: float
) -> None:
    """Background loop: runs at start-up and then every `interval_s` seconds."""
    while True:
        try:
            await run_pending(sessionmaker, storage)
        except asyncio.CancelledError:
            raise
        except Exception:  # never let the sweeper die (e.g. DB briefly unavailable)
            log.exception("storage_cleanup_sweep_failed")
        await asyncio.sleep(interval_s)
