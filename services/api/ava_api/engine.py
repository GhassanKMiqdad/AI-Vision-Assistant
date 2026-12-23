"""AI engine wiring. The API depends only on :class:`ava_ai.contracts.AnalysisEngine`.

The concrete orchestrator is imported lazily inside :func:`get_engine` so that the
API (and its tests, which override this dependency with a fake) never require the
orchestrator code to exist at import time. If it cannot be built, an
:class:`UnavailableEngine` is used: capabilities report ``unavailable`` and calls
raise ``ProviderUnavailable`` (→ 503 for analyses, failed assistant message for chat).
"""

from __future__ import annotations

import logging
from dataclasses import dataclass
from functools import lru_cache

from ava_ai.agent import AgentLimits, ChatModel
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
        status = ProviderStatus(
            provider="none", model=None, mode="unavailable", languages=[], note=self.note
        )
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
        from ava_ai.orchestrator import build_orchestrator
        from ava_ai.settings import AISettings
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


# --------------------------------------------------------------------------- agent


@dataclass(frozen=True, slots=True)
class AgentRuntime:
    """The configured tool-calling model plus loop limits (None when not configured)."""

    model: ChatModel
    limits: AgentLimits


def _unconfigured_agent_status(note: str) -> ProviderStatus:
    return ProviderStatus(provider="none", model=None, mode="unavailable", languages=[], note=note)


@lru_cache(maxsize=1)
def _default_agent() -> tuple[AgentRuntime | None, ProviderStatus]:
    try:
        from ava_ai.agent import agent_status, build_chat_model
        from ava_ai.settings import AISettings

        settings = AISettings.from_env()
        model = build_chat_model(settings)
    except Exception:
        log.exception("agent_build_failed")
        return None, _unconfigured_agent_status("Agent failed to start; see server logs")
    if model is None:
        return None, agent_status(settings)
    limits = AgentLimits(
        max_steps=settings.agent_max_steps,
        # `describe_image` waits for the vision model, which has its own (longer) limit.
        tool_timeout_s=max(AgentLimits().tool_timeout_s, settings.vision_timeout_s + 10),
    )
    return AgentRuntime(model, limits), model.status()


def get_agent_runtime() -> AgentRuntime | None:
    """FastAPI dependency. Tests override it with a scripted model."""
    return _default_agent()[0]


def agent_capability(runtime: AgentRuntime | None) -> ProviderStatus:
    if runtime is not None:
        return runtime.model.status()
    return _default_agent()[1]
