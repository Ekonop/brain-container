"""Backend services: document store (RAG), plugins, LLM client.

The default document store is a dependency-free in-memory keyword store, so
the brain runs anywhere with no embedding model. Set RAG_BACKEND=chroma
(and install requirements-rag.txt) for ChromaDB vector search.
"""

import ast
import operator
import re
from collections import Counter
from typing import Optional

import httpx

from app.config import settings
from app.providers import get_provider


# ---------- Document store ----------
def chunk_text(text: str, chunk_size: int = 500, overlap: int = 50) -> list[str]:
    """Split text into overlapping word chunks."""
    words = text.split()
    chunks = []
    step = max(1, chunk_size - overlap)
    for i in range(0, len(words), step):
        chunk = " ".join(words[i : i + chunk_size])
        if chunk.strip():
            chunks.append(chunk)
        if i + chunk_size >= len(words):
            break
    return chunks


class MemoryStore:
    """Keyword-overlap retrieval. No models, no downloads, process-local."""

    def __init__(self):
        self._collections: dict[str, list[dict]] = {}

    def ingest(self, collection_id: str, text: str, filename: str) -> int:
        chunks = chunk_text(text)
        store = self._collections.setdefault(collection_id, [])
        # Re-ingesting the same filename replaces its old chunks.
        store[:] = [c for c in store if c["source"] != filename]
        for i, chunk in enumerate(chunks):
            store.append({"text": chunk, "source": filename, "chunk_index": i})
        return len(chunks)

    def query(self, collection_id: str, query: str, top_k: int = 5) -> list[dict]:
        terms = Counter(re.findall(r"[a-z0-9]+", query.lower()))
        if not terms:
            return []
        scored = []
        for chunk in self._collections.get(collection_id, []):
            words = Counter(re.findall(r"[a-z0-9]+", chunk["text"].lower()))
            score = sum(min(words[t], c) for t, c in terms.items() if t in words)
            if score:
                scored.append((score, chunk))
        scored.sort(key=lambda s: -s[0])
        return [
            {"text": c["text"], "source": c["source"], "distance": 1.0 / (1 + score)}
            for score, c in scored[:top_k]
        ]


class ChromaStore:
    """ChromaDB-backed store. Imported lazily; needs requirements-rag.txt."""

    def __init__(self):
        import chromadb
        from chromadb.config import Settings as ChromaSettings

        self._client = chromadb.PersistentClient(
            path=settings.chroma_persist_dir,
            settings=ChromaSettings(anonymized_telemetry=False),
        )

    def _collection(self, collection_id: str):
        return self._client.get_or_create_collection(
            name=collection_id, metadata={"hnsw:space": "cosine"}
        )

    def ingest(self, collection_id: str, text: str, filename: str) -> int:
        collection = self._collection(collection_id)
        chunks = chunk_text(text)
        if not chunks:
            return 0
        ids = [f"{filename}::chunk_{i}" for i in range(len(chunks))]
        metadatas = [{"source": filename, "chunk_index": i} for i in range(len(chunks))]
        collection.upsert(documents=chunks, ids=ids, metadatas=metadatas)
        return len(chunks)

    def query(self, collection_id: str, query: str, top_k: int = 5) -> list[dict]:
        collection = self._collection(collection_id)
        try:
            if collection.count() == 0:
                return []
            results = collection.query(
                query_texts=[query], n_results=min(top_k, collection.count())
            )
        except Exception:
            return []
        docs = results.get("documents", [[]])[0]
        metas = results.get("metadatas", [[]])[0]
        distances = results.get("distances", [[]])[0]
        return [
            {"text": doc, "source": meta.get("source", ""), "distance": dist}
            for doc, meta, dist in zip(docs, metas, distances)
        ]


_store = None


def get_store():
    global _store
    if _store is None:
        if (settings.rag_backend or "memory").lower() == "chroma":
            try:
                _store = ChromaStore()
            except Exception:
                # Degrade gracefully: a missing optional dep must not take
                # the whole brain down.
                _store = MemoryStore()
        else:
            _store = MemoryStore()
    return _store


def rag_backend_name() -> str:
    return "chroma" if isinstance(get_store(), ChromaStore) else "memory"


def ingest_document(collection_id: str, text: str, filename: str) -> int:
    return get_store().ingest(collection_id, text, filename)


def query_collection(collection_id: str, query: str, top_k: int = 5) -> list[dict]:
    return get_store().query(collection_id, query, top_k=top_k)


# ---------- Plugins ----------
_SAFE_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.Pow: operator.pow,
    ast.Mod: operator.mod,
    ast.USub: operator.neg,
}


def _safe_eval(node):
    if isinstance(node, ast.Expression):
        return _safe_eval(node.body)
    if isinstance(node, ast.Constant):
        if isinstance(node.value, (int, float)):
            return node.value
        raise ValueError("Unsupported constant")
    if isinstance(node, ast.BinOp):
        op = _SAFE_OPS.get(type(node.op))
        if op is None:
            raise ValueError("Unsupported operator")
        return op(_safe_eval(node.left), _safe_eval(node.right))
    if isinstance(node, ast.UnaryOp):
        op = _SAFE_OPS.get(type(node.op))
        if op is None:
            raise ValueError("Unsupported operator")
        return op(_safe_eval(node.operand))
    raise ValueError("Unsupported expression")


def calculator(expr: str) -> str:
    """Safely evaluate a math expression."""
    try:
        return str(_safe_eval(ast.parse(expr, mode="eval")))
    except Exception as e:
        return f"Error: {e}"


async def web_search(query: str) -> list[dict]:
    """Search via SearXNG, if one is configured."""
    if not settings.searxng_url:
        return [{"error": "web_search disabled: set SEARXNG_URL to enable"}]
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            resp = await client.get(
                f"{settings.searxng_url.rstrip('/')}/search",
                params={"q": query, "format": "json", "categories": "general"},
            )
            resp.raise_for_status()
            results = resp.json().get("results", [])[:5]
            return [
                {
                    "title": r.get("title", ""),
                    "url": r.get("url", ""),
                    "snippet": r.get("content", ""),
                }
                for r in results
            ]
    except Exception as e:
        return [{"error": str(e)}]


# ---------- LLM client ----------
async def llm_chat(messages: list[dict], temperature: float = 0.7) -> str:
    """Call the configured LLM provider. Raises ProviderError on failure."""
    return await get_provider().chat(messages, temperature)


PLUGIN_REGISTRY = {
    "calculator": {"handler": calculator, "async": False},
    "web_search": {"handler": web_search, "async": True},
}
