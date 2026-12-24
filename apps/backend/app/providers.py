"""LLM provider abstraction.

No provider here requires a local model by default:
- ``mock`` (default): zero-resource demo provider, echoes with context.
- ``ollama``: the user's own Ollama via its OpenAI-compatible /v1 API.
- ``openai_compatible``: any OpenAI-compatible endpoint with the user's own
  API key (Groq, OpenRouter, Gemini's compatibility layer, DeepSeek, ...).
- ``llamacpp`` / ``deepseek`` / ``tpu``: legacy providers, kept working.
"""

import json
from typing import AsyncIterator, Optional

import httpx

from app.config import settings


class ProviderError(RuntimeError):
    """Raised when the configured provider cannot answer."""


class LLMProvider:
    name = "base"
    model = ""

    async def chat(self, messages: list[dict], temperature: float = 0.7) -> str:
        raise NotImplementedError

    async def chat_stream(
        self, messages: list[dict], temperature: float = 0.7
    ) -> AsyncIterator[str]:
        # Default: stream the finished answer in small chunks.
        answer = await self.chat(messages, temperature)
        for i in range(0, len(answer), 20):
            yield answer[i : i + 20]


class MockProvider(LLMProvider):
    """Demo provider: no model, no key, no GPU.

    Answers deterministically from the last user message plus any retrieved
    context the routes injected, so connect/chat/RAG are fully testable.
    """

    name = "mock"
    model = "mock-1"

    async def chat(self, messages: list[dict], temperature: float = 0.7) -> str:
        last_user = ""
        context = ""
        for m in messages:
            if m.get("role") == "user":
                last_user = m.get("content", "")
            if m.get("role") == "system" and "Context:" in m.get("content", ""):
                context = m["content"].split("Context:", 1)[1].strip()
        # Routes may also inline context into the user turn.
        if last_user.startswith("Context:") and "\n\nQuestion:" in last_user:
            context, last_user = last_user.split("\n\nQuestion:", 1)
            context = context.removeprefix("Context:").strip()
            last_user = last_user.strip()

        lines = [
            "[mock provider — no model configured yet]",
            f"You said: {last_user}",
        ]
        if context and context not in ("No relevant documents found.", "No relevant documents."):
            snippet = context[:400].strip()
            lines.append(f"From your documents: {snippet}")
        lines.append(
            "Set LLM_PROVIDER=ollama (your own Ollama) or "
            "LLM_PROVIDER=openai_compatible with OPENAI_API_KEY (e.g. a free "
            "Groq key) in .env for real answers."
        )
        return "\n\n".join(lines)


class OpenAICompatibleProvider(LLMProvider):
    """Any OpenAI-compatible chat endpoint (Ollama, Groq, OpenRouter, ...)."""

    name = "openai_compatible"

    def __init__(
        self,
        base_url: str,
        model: str,
        api_key: Optional[str] = None,
        name: Optional[str] = None,
    ):
        self.base_url = (base_url or "").rstrip("/")
        self.model = model
        self.api_key = api_key or None
        if name:
            self.name = name

    def _headers(self) -> dict:
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["Authorization"] = f"Bearer {self.api_key}"
        return headers

    def _check_config(self) -> None:
        if not self.base_url:
            raise ProviderError(
                f"{self.name} provider has no base URL configured. "
                "Check your .env (see .env.example)."
            )
        if not self.model:
            raise ProviderError(f"{self.name} provider has no model configured.")

    async def chat(self, messages: list[dict], temperature: float = 0.7) -> str:
        self._check_config()
        payload = {
            "model": self.model,
            "messages": messages,
            "temperature": temperature,
            "stream": False,
        }
        try:
            async with httpx.AsyncClient(timeout=120) as client:
                resp = await client.post(
                    f"{self.base_url}/chat/completions",
                    json=payload,
                    headers=self._headers(),
                )
                resp.raise_for_status()
                return resp.json()["choices"][0]["message"]["content"]
        except ProviderError:
            raise
        except Exception as e:
            raise ProviderError(f"{self.name} provider unavailable: {e}") from e

    async def chat_stream(
        self, messages: list[dict], temperature: float = 0.7
    ) -> AsyncIterator[str]:
        self._check_config()
        payload = {
            "model": self.model,
            "messages": messages,
            "temperature": temperature,
            "stream": True,
        }
        try:
            async with httpx.AsyncClient(timeout=120) as client:
                async with client.stream(
                    "POST",
                    f"{self.base_url}/chat/completions",
                    json=payload,
                    headers=self._headers(),
                ) as resp:
                    resp.raise_for_status()
                    async for line in resp.aiter_lines():
                        if line.startswith("data: ") and line != "data: [DONE]":
                            try:
                                chunk = json.loads(line[6:])
                                delta = (
                                    chunk["choices"][0]
                                    .get("delta", {})
                                    .get("content", "")
                                )
                                if delta:
                                    yield delta
                            except Exception:
                                continue
        except ProviderError:
            raise
        except Exception as e:
            raise ProviderError(f"{self.name} provider unavailable: {e}") from e


# Legacy names kept as thin aliases so old configs keep working.
class LlamaCppProvider(OpenAICompatibleProvider):
    def __init__(self, base_url: str, model: str):
        super().__init__(base_url, model, name="llamacpp")


class DeepSeekProvider(OpenAICompatibleProvider):
    def __init__(self, api_key: str, model: str = "deepseek-chat",
                 base_url: str = "https://api.deepseek.com/v1"):
        super().__init__(base_url, model, api_key=api_key, name="deepseek")


class TPUProvider(OpenAICompatibleProvider):
    def __init__(self, base_url: str, model: str, api_key: Optional[str] = None):
        super().__init__(base_url, model, api_key=api_key, name="tpu")


AVAILABLE_PROVIDERS = [
    "mock",
    "ollama",
    "openai_compatible",
    "llamacpp",
    "deepseek",
    "tpu",
]


def get_provider() -> LLMProvider:
    """Factory: create the configured LLM provider."""
    provider_type = (settings.llm_provider or "mock").strip().lower()
    if provider_type == "mock":
        return MockProvider()
    if provider_type == "ollama":
        return OpenAICompatibleProvider(
            settings.ollama_base_url, settings.ollama_model, name="ollama"
        )
    if provider_type in ("openai_compatible", "cloud", "groq", "openrouter"):
        if not settings.openai_api_key:
            raise ProviderError(
                "openai_compatible provider needs OPENAI_API_KEY in .env "
                "(your own key, e.g. from Groq/OpenRouter)."
            )
        return OpenAICompatibleProvider(
            settings.openai_base_url,
            settings.openai_model,
            api_key=settings.openai_api_key,
        )
    if provider_type == "deepseek":
        return DeepSeekProvider(
            api_key=settings.deepseek_api_key,
            model=settings.deepseek_model,
            base_url=settings.deepseek_base_url,
        )
    if provider_type == "tpu":
        return TPUProvider(base_url=settings.tpu_base_url, model=settings.tpu_model)
    if provider_type == "llamacpp":
        return LlamaCppProvider(base_url=settings.llm_base_url, model=settings.llm_model)
    raise ProviderError(
        f"Unknown LLM_PROVIDER '{provider_type}'. "
        f"Choose one of: {', '.join(AVAILABLE_PROVIDERS)}."
    )
