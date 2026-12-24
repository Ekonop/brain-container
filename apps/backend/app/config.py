from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    api_host: str = "0.0.0.0"
    api_port: int = 8000
    # Empty = auth disabled (local demo only). Set a long random value before
    # exposing the brain on your LAN or through a tunnel.
    api_key: str = ""

    # RAG storage. "memory" = built-in keyword store, zero extra deps/models.
    # "chroma" = ChromaDB (install requirements-rag.txt; its default embedding
    # function downloads a model on first use).
    rag_backend: str = "memory"
    chroma_persist_dir: str = "/data/chroma"
    searxng_url: str = ""  # optional; web_search plugin disabled when empty
    # Public URL phones should use to reach this brain (LAN IP or tunnel).
    # Used in QR pairing payloads; empty = derive from the request Host.
    brain_public_url: str = ""
    # Max document upload size for /ingest (bytes).
    max_upload_bytes: int = 25 * 1024 * 1024

    # LLM provider. Default "mock" needs no model, no key, no GPU: it echoes
    # with any retrieved context so the whole stack is verifiable anywhere.
    # Real options:
    #   ollama            -> your own Ollama (OpenAI-compatible /v1)
    #   openai_compatible -> any OpenAI-compatible endpoint + key
    #                        (Groq, OpenRouter, Gemini compat, DeepSeek, ...)
    #   llamacpp / deepseek / tpu -> legacy providers, still supported
    llm_provider: str = "mock"
    llm_base_url: str = "http://llamacpp:8080/v1"
    llm_model: str = "mock-1"

    # Ollama (user's own machine; from Docker use host.docker.internal)
    ollama_base_url: str = "http://host.docker.internal:11434/v1"
    ollama_model: str = "llama3.2"

    # Cloud / generic OpenAI-compatible provider (user's own API key)
    openai_base_url: str = "https://api.groq.com/openai/v1"
    openai_model: str = "llama-3.3-70b-versatile"
    openai_api_key: str = ""

    # DeepSeek settings (legacy alias of openai_compatible)
    deepseek_api_key: str = ""
    deepseek_model: str = "deepseek-chat"
    deepseek_base_url: str = "https://api.deepseek.com/v1"

    # Kaggle TPU settings (legacy)
    tpu_base_url: str = ""
    tpu_model: str = "gemma-2-9b-it"


settings = Settings()
