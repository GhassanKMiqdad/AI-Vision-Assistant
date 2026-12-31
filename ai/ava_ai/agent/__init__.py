"""Tool-using agent: model protocol, tool registry, permission model and the agent loop.

Public API:
    build_chat_model(settings) -> ChatModel | None
    AgentRunner, AgentLimits, run_to_completion
    Tool, ToolArgs, ToolRegistry, ToolFailure, compute_tool
"""

from __future__ import annotations

from ava_ai.agent.models import ChatModel, OllamaChatModel, OpenAICompatibleChatModel
from ava_ai.agent.runner import AgentLimits, AgentRunner, run_to_completion
from ava_ai.agent.tools import Tool, ToolArgs, ToolFailure, ToolRegistry, compute_tool
from ava_ai.agent.types import DEFAULT_PERMISSIONS, AgentEvent, AgentResult, Permission
from ava_ai.contracts import ProviderStatus
from ava_ai.settings import AISettings

__all__ = [
    "DEFAULT_PERMISSIONS",
    "AgentEvent",
    "AgentLimits",
    "AgentResult",
    "AgentRunner",
    "ChatModel",
    "Permission",
    "Tool",
    "ToolArgs",
    "ToolFailure",
    "ToolRegistry",
    "agent_status",
    "build_chat_model",
    "compute_tool",
    "run_to_completion",
]


def build_chat_model(settings: AISettings) -> ChatModel | None:
    """The configured tool-calling model, or None when the agent is not configured."""
    url, model = settings.resolved_agent_base_url, settings.resolved_agent_model
    if settings.agent_provider == "none" or not url or not model:
        return None
    if settings.agent_provider == "ollama":
        return OllamaChatModel(
            base_url=url,
            model=model,
            timeout_s=settings.agent_timeout_s,
            api_key=settings.agent_api_key,
            num_ctx=settings.ollama_num_ctx,
        )
    return OpenAICompatibleChatModel(
        base_url=url,
        model=model,
        timeout_s=settings.agent_timeout_s,
        api_key=settings.agent_api_key,
    )


def agent_status(settings: AISettings) -> ProviderStatus:
    model = build_chat_model(settings)
    if model is None:
        return ProviderStatus(
            provider="none",
            model=None,
            mode="unavailable",
            languages=[],
            note="No agent model configured. Run a local model with Ollama and set "
            "AVA_AGENT_PROVIDER=ollama (see docs/engineering/LOCAL_AI_SETUP.md).",
        )
    return model.status()
