"""AI engine wiring. The API depends only on :class:`ava_ai.contracts.AnalysisEngine`.

The concrete orchestrator is imported lazily inside :func:`get_engine` so that the
API (and its tests, which override this dependency with a fake) never require the
orchestrator code to exist at import time. If it cannot be built, an
:class:`UnavailableEngine` is used: capabilities report ``unavailable`` and calls
raise ``ProviderUnavailable`` (→ 503 for analyses, failed assistant message for chat).
"""

from __future__ import annotations

import logging
from functools import lru_cache

from ava_ai.contracts import (
    AnalysisEngine,
    AnalysisKind,
    AnalysisOutcome,
    AnswerContext,
    AnswerOutcome,
    CapabilitiesReport,
    Language,
    PreparedImage,
    ProviderStatus,
    ProviderUnavailable,
)

log = logging.getLogger("ava_api.engine")


class UnavailableEngine:
    """Honest fallback when no AI stack could be configured."""

    def __init__(self, note: str = "AI engine is not configured") -> None:
        self.note = note

    def capabilities(self) -> CapabilitiesReport:
        status = ProviderStatus(provider="none", model=None, mode="unavailable", languages=[], note=self.note)
        return CapabilitiesReport(vision=status, ocr=status, detection=status)

    async def analyse(
        self, kind: AnalysisKind, image: PreparedImage, *, language: Language
    ) -> AnalysisOutcome:
        raise ProviderUnavailable(self.note, provider="none")

    async def answer(
        self, image: PreparedImage, *, question: str, context: AnswerContext, language: Language
    ) -> AnswerOutcome:
        raise ProviderUnavailable(self.note, provider="none")


@lru_cache(maxsize=1)
def _default_engine() -> AnalysisEngine:
    try:
        from ava_ai.orchestrator import build_orchestrator  # noqa: PLC0415 - lazy by design
        from ava_ai.settings import AISettings  # noqa: PLC0415
    except ImportError:
        log.warning("ai_engine_import_failed", exc_info=True)
        return UnavailableEngine()
    try:
        engine = build_orchestrator(AISettings.from_env())
    except Exception:
        log.exception("ai_engine_build_failed")
        return UnavailableEngine("AI engine failed to start; see server logs")
    return engine


def get_engine() -> AnalysisEngine:
    """FastAPI dependency. Tests override it via ``app.dependency_overrides``."""
    return _default_engine()
