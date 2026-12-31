"""Settings that decide whether a small local machine can run the models at all."""

from __future__ import annotations

import json
from pathlib import Path

import httpx
import pytesseract
import pytest

from ava_ai.agent import build_chat_model
from ava_ai.agent.types import ChatMessage
from ava_ai.contracts import AnswerContext, PreparedImage
from ava_ai.doctor import check_tesseract
from ava_ai.orchestrator import build_vision_provider
from ava_ai.providers.vision_ollama import OllamaVisionProvider
from ava_ai.settings import AISettings


@pytest.fixture
def env_file(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    for name in ("AVA_VISION_PROVIDER", "AVA_VISION_MODEL", "AVA_TESSERACT_CMD"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.delenv("AVA_ENV_FILE")
    monkeypatch.chdir(tmp_path)
    return tmp_path / ".env"


def test_engine_reads_the_env_file_and_variables_win(
    env_file: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # PowerShell 5.1 writes a byte-order mark; a Windows path has backslashes and spaces.
    env_file.write_text(
        "AVA_VISION_PROVIDER=ollama\nAVA_VISION_MODEL=from-file\n"
        "AVA_TESSERACT_CMD=C:\\Program Files\\Tesseract-OCR\\tesseract.exe\n",
        encoding="utf-8-sig",
    )
    monkeypatch.setenv("AVA_VISION_MODEL", "from-shell")
    s = AISettings.from_env()
    assert (s.vision_provider, s.vision_model) == ("ollama", "from-shell")
    assert s.tesseract_cmd == r"C:\Program Files\Tesseract-OCR\tesseract.exe"


def test_env_file_is_found_from_the_repository_root(env_file: Path) -> None:
    api = env_file.parent / "services" / "api"
    api.mkdir(parents=True)
    (api / ".env").write_text("AVA_VISION_PROVIDER=ollama\n")
    assert AISettings.from_env().vision_provider == "ollama"


async def test_both_ollama_models_ask_for_the_same_window_and_no_hidden_reasoning(
    solid_image: PreparedImage,
) -> None:
    """A different `num_ctx` makes Ollama reload the model between the two uses."""
    sent: list[dict] = []

    def handler(request: httpx.Request) -> httpx.Response:
        sent.append(json.loads(request.content))
        return httpx.Response(200, json={"message": {"role": "assistant", "content": "ok"}})

    settings = AISettings(vision_provider="ollama", agent_provider="ollama", ollama_num_ctx=6144)
    vision = build_vision_provider(settings)
    agent = build_chat_model(settings)
    assert isinstance(vision, OllamaVisionProvider) and agent is not None
    for client in (vision, agent):
        client._transport = httpx.MockTransport(handler)  # type: ignore[attr-defined]
    await agent.chat([ChatMessage("user", "hi")], [])
    await vision.answer(solid_image, question="?", context=AnswerContext(), language="en")
    describe, _ = vision.describe_payload(solid_image, language="en", context=None)
    for payload in (*sent, describe):
        assert payload["options"]["num_ctx"] == 6144
        assert payload["think"] is False


def test_doctor_checks_the_configured_tesseract(monkeypatch: pytest.MonkeyPatch) -> None:
    # The command is global to pytesseract; restore it for the OCR tests.
    monkeypatch.setattr(pytesseract.pytesseract, "tesseract_cmd", "tesseract")
    check = check_tesseract(AISettings(tesseract_cmd="/nowhere/tesseract"))
    assert not check.ok and "AVA_TESSERACT_CMD" in check.detail
