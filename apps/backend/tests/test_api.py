"""Backend smoke tests: mock provider, no model/key/GPU needed."""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
os.environ.setdefault("LLM_PROVIDER", "mock")
os.environ.setdefault("API_KEY", "")

from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health_mock():
    r = client.get("/health")
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ok"
    assert body["llm_provider"] == "mock"
    assert body["rag_backend"] == "memory"


def test_providers_lists_mock_first():
    r = client.get("/providers")
    assert r.status_code == 200
    assert r.json()["available"][0] == "mock"
    assert "ollama" in r.json()["available"]
    assert "openai_compatible" in r.json()["available"]


def test_query_mock_echo():
    r = client.post("/query", json={"query": "hello brain"})
    assert r.status_code == 200
    assert "hello brain" in r.json()["answer"]
    assert "mock" in r.json()["answer"]


def test_ingest_then_query_uses_context():
    r = client.post(
        "/ingest",
        files={"file": ("notes.txt", b"KIITPulse is a campus radar app.", "text/plain")},
    )
    assert r.status_code == 200
    assert r.json()["chunks"] >= 1
    r = client.post("/query", json={"query": "What is KIITPulse?"})
    assert r.status_code == 200
    assert "campus radar" in r.json()["answer"]
    assert "notes.txt" in r.json()["sources"]


def test_chat_completions_openai_shape():
    r = client.post(
        "/v1/chat/completions",
        json={"messages": [{"role": "user", "content": "ping"}]},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["object"] == "chat.completion"
    assert "ping" in body["choices"][0]["message"]["content"]


def test_calculator_plugin():
    r = client.post("/query", json={"query": "calculate 6*7"})
    assert "42" in r.json()["answer"]


def test_auth_enforced_when_key_set(monkeypatch):
    from app.config import settings

    monkeypatch.setattr(settings, "api_key", "test-secret")
    assert client.get("/providers").status_code == 401
    assert client.get("/providers", headers={"X-API-Key": "wrong"}).status_code == 403
    assert client.get("/providers", headers={"X-API-Key": "test-secret"}).status_code == 200
    # Health stays public for container healthchecks / connect-screen probe.
    assert client.get("/health").status_code == 200
