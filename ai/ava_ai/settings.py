"""Engine configuration, read from `AVA_*` environment variables.

All settings are optional and default to the safest, free configuration: no vision
model (honest *basic* mode), local Tesseract OCR, demo mode off.
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from typing import Literal, Self

from dotenv import dotenv_values
from pydantic import BaseModel, ConfigDict, Field, SecretStr, model_validator

VisionProviderName = Literal["none", "ollama", "openai_compatible", "demo"]
OCRProviderName = Literal["tesseract", "none"]
AgentProviderName = Literal["none", "ollama", "openai_compatible"]

DEFAULT_OLLAMA_URL = "http://localhost:11434"
DEFAULT_OLLAMA_MODEL = "qwen2.5vl:7b"
DEFAULT_OPENAI_COMPATIBLE_URL = "http://localhost:8000/v1"
DEFAULT_OPENAI_COMPATIBLE_MODEL = "Qwen/Qwen2.5-VL-7B-Instruct"
# Agent (tool-calling) model. Qwen3 has native tool calling in Ollama; 8B fits 16 GB RAM.
DEFAULT_AGENT_OLLAMA_MODEL = "qwen3:8b"
# LM Studio's default; vLLM users set AVA_AGENT_BASE_URL (port 8000 is the AVA API itself).
DEFAULT_AGENT_OPENAI_COMPATIBLE_URL = "http://localhost:1234/v1"

# Same window for the vision and the agent model, so one model can serve both without Ollama
# reloading it. Ollama's own default is 4096 below 24 GB of VRAM, which silently drops the
# start of an agent run (rules and tools).
DEFAULT_OLLAMA_NUM_CTX = 8192

_ENV_FILES = (".env", "services/api/.env")

_TRUE = {"1", "true", "yes", "on"}
_FALSE = {"0", "false", "no", "off", ""}


def _parse_bool(name: str, raw: str) -> bool:
    value = raw.strip().lower()
    if value in _TRUE:
        return True
    if value in _FALSE:
        return False
    raise ValueError(f"{name} must be a boolean (true/false), got {raw!r}")


def runtime_env() -> dict[str, str]:
    """Process variables over the project's `.env` file (from `services/api` or the root).

    `AVA_ENV_FILE` names another file; empty means no file.
    """
    named = os.environ.get("AVA_ENV_FILE")
    candidates = _ENV_FILES if named is None else (named,) if named else ()
    path = next((p for p in candidates if os.path.isfile(p)), None)
    values = dotenv_values(path, encoding="utf-8-sig") if path else {}
    return {**{k: v for k, v in values.items() if v is not None}, **os.environ}


class AISettings(BaseModel):
    """Validated engine settings. Construct directly in tests, or with `from_env()`."""

    model_config = ConfigDict(extra="forbid", frozen=True)

    vision_provider: VisionProviderName = "none"
    vision_base_url: str | None = None
    vision_model: str | None = None
    vision_api_key: SecretStr | None = None
    vision_timeout_s: float = Field(default=60.0, gt=0, le=600)

    # Context window for both Ollama models. Smaller saves VRAM, but long agent runs need room.
    ollama_num_ctx: int = Field(default=DEFAULT_OLLAMA_NUM_CTX, ge=2048, le=262_144)

    ocr_provider: OCRProviderName = "tesseract"
    tesseract_cmd: str | None = None
    ocr_timeout_s: float = Field(default=30.0, gt=0, le=600)
    # Max concurrent Tesseract processes (each one is CPU-bound).
    ocr_max_concurrency: int = Field(default=2, ge=1, le=32)

    demo_mode: bool = False

    agent_provider: AgentProviderName = "none"
    agent_base_url: str | None = None
    agent_model: str | None = None
    agent_api_key: SecretStr | None = None
    agent_timeout_s: float = Field(default=180.0, gt=0, le=900)
    agent_max_steps: int = Field(default=6, ge=1, le=12)

    @model_validator(mode="after")
    def _check(self) -> Self:
        if self.vision_provider == "demo" and not self.demo_mode:
            raise ValueError(
                "AVA_VISION_PROVIDER=demo requires AVA_DEMO_MODE=true "
                "(demo data must be an explicit opt-in)"
            )
        if self.agent_provider == "openai_compatible" and not self.agent_model:
            raise ValueError("AVA_AGENT_PROVIDER=openai_compatible requires AVA_AGENT_MODEL")
        return self

    # -- resolved values ------------------------------------------------------

    @property
    def resolved_vision_base_url(self) -> str | None:
        if self.vision_base_url:
            return self.vision_base_url.rstrip("/")
        if self.vision_provider == "ollama":
            return DEFAULT_OLLAMA_URL
        if self.vision_provider == "openai_compatible":
            return DEFAULT_OPENAI_COMPATIBLE_URL
        return None

    @property
    def resolved_vision_model(self) -> str | None:
        if self.vision_model:
            return self.vision_model
        if self.vision_provider == "ollama":
            return DEFAULT_OLLAMA_MODEL
        if self.vision_provider == "openai_compatible":
            return DEFAULT_OPENAI_COMPATIBLE_MODEL
        return None

    @property
    def resolved_agent_base_url(self) -> str | None:
        if self.agent_base_url:
            return self.agent_base_url.rstrip("/")
        if self.agent_provider == "ollama":
            return DEFAULT_OLLAMA_URL
        if self.agent_provider == "openai_compatible":
            return DEFAULT_AGENT_OPENAI_COMPATIBLE_URL
        return None

    @property
    def resolved_agent_model(self) -> str | None:
        if self.agent_model:
            return self.agent_model
        if self.agent_provider == "ollama":
            return DEFAULT_AGENT_OLLAMA_MODEL
        return None

    # -- construction ---------------------------------------------------------

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> AISettings:
        """Read `AVA_*` variables (from `runtime_env()` unless `env` is given).

        Raises `pydantic.ValidationError` / `ValueError` on invalid values, so a
        misconfigured deployment fails at start-up rather than on the first request.
        """
        source = runtime_env() if env is None else env

        def get(name: str) -> str | None:
            raw = source.get(name)
            if raw is None or not raw.strip():
                return None
            return raw.strip()

        data: dict[str, object] = {}
        if (v := get("AVA_VISION_PROVIDER")) is not None:
            data["vision_provider"] = v.lower()
        if (v := get("AVA_VISION_BASE_URL")) is not None:
            data["vision_base_url"] = v
        if (v := get("AVA_VISION_MODEL")) is not None:
            data["vision_model"] = v
        if (v := get("AVA_VISION_API_KEY")) is not None:
            data["vision_api_key"] = SecretStr(v)
        if (v := get("AVA_VISION_TIMEOUT_S")) is not None:
            data["vision_timeout_s"] = float(v)
        if (v := get("AVA_OLLAMA_NUM_CTX")) is not None:
            data["ollama_num_ctx"] = int(v)
        if (v := get("AVA_OCR_PROVIDER")) is not None:
            data["ocr_provider"] = v.lower()
        if (v := get("AVA_TESSERACT_CMD")) is not None:
            data["tesseract_cmd"] = v
        if (v := get("AVA_OCR_TIMEOUT_S")) is not None:
            data["ocr_timeout_s"] = float(v)
        if (v := get("AVA_OCR_MAX_CONCURRENCY")) is not None:
            data["ocr_max_concurrency"] = int(v)
        if (v := get("AVA_AGENT_PROVIDER")) is not None:
            data["agent_provider"] = v.lower()
        if (v := get("AVA_AGENT_BASE_URL")) is not None:
            data["agent_base_url"] = v
        if (v := get("AVA_AGENT_MODEL")) is not None:
            data["agent_model"] = v
        if (v := get("AVA_AGENT_API_KEY")) is not None:
            data["agent_api_key"] = SecretStr(v)
        if (v := get("AVA_AGENT_TIMEOUT_S")) is not None:
            data["agent_timeout_s"] = float(v)
        if (v := get("AVA_AGENT_MAX_STEPS")) is not None:
            data["agent_max_steps"] = int(v)
        if (v := source.get("AVA_DEMO_MODE")) is not None:
            data["demo_mode"] = _parse_bool("AVA_DEMO_MODE", v)
        return cls.model_validate(data)
