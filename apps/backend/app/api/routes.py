import json
import re
from typing import Optional

from fastapi import APIRouter, Depends, Header, HTTPException, Request, Response, UploadFile, File, WebSocket, WebSocketDisconnect
from pydantic import BaseModel

from app.config import settings
from app.providers import AVAILABLE_PROVIDERS, ProviderError, get_provider
from app.services import (
    ingest_document,
    query_collection,
    calculator,
    rag_backend_name,
    web_search,
    llm_chat,
    PLUGIN_REGISTRY,
)

router = APIRouter()


def require_api_key(x_api_key: Optional[str] = Header(default=None)):
    if not settings.api_key:
        return None  # auth disabled (local demo); set API_KEY to enable
    if not x_api_key:
        raise HTTPException(status_code=401, detail="Missing X-API-Key")
    if x_api_key != settings.api_key:
        raise HTTPException(status_code=403, detail="Invalid API key")
    return x_api_key


class QueryRequest(BaseModel):
    query: str
    collection_id: Optional[str] = "default"


class IngestResponse(BaseModel):
    status: str
    message: str
    chunks: int = 0


@router.get("/health")
async def health():
    try:
        provider = get_provider()
        provider_name, model = provider.name, provider.model
    except ProviderError as e:
        provider_name, model = settings.llm_provider, ""
        return {
            "status": "degraded",
            "service": "brain-container-backend",
            "llm_provider": provider_name,
            "model": model,
            "auth_enabled": bool(settings.api_key),
            "rag_backend": rag_backend_name(),
            "detail": str(e),
        }
    return {
        "status": "ok",
        "service": "brain-container-backend",
        "llm_provider": provider_name,
        "model": model,
        "auth_enabled": bool(settings.api_key),
        "rag_backend": rag_backend_name(),
    }


@router.post("/tpu/connect")
async def tpu_connect(payload: dict, _=Depends(require_api_key)):
    """Test and save TPU connection."""
    import httpx
    url = payload.get("url", "").rstrip("/")
    if not url:
        raise HTTPException(status_code=400, detail="URL required")
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            resp = await client.get(f"{url}/health")
            data = resp.json()
            return {"status": "connected", "model": data.get("model"), "tpu_cores": data.get("tpu_cores"), "url": url}
    except Exception as e:
        raise HTTPException(status_code=502, detail=f"Cannot reach TPU: {e}")


@router.get("/providers")
async def list_providers(_=Depends(require_api_key)):
    return {
        "current": settings.llm_provider,
        "available": AVAILABLE_PROVIDERS,
        "note": (
            "Set LLM_PROVIDER in .env: mock (demo, no model), ollama "
            "(your own Ollama), or openai_compatible with OPENAI_API_KEY "
            "(e.g. Groq/OpenRouter). No local model is required."
        ),
    }


@router.get("/plugins")
async def list_plugins(_=Depends(require_api_key)):
    return [
        {"name": "web_search", "enabled": bool(settings.searxng_url), "description": "Search the web via SearXNG"},
        {"name": "calculator", "enabled": True, "description": "Safe math expression evaluation"},
        {"name": "python_executor", "enabled": False, "description": "Sandboxed Python (RestrictedPython)"},
        {"name": "file_browser", "enabled": True, "description": "Browse indexed files (scoped)"},
    ]


@router.post("/plugins/{name}/run")
async def run_plugin(name: str, payload: dict, _=Depends(require_api_key)):
    if name not in PLUGIN_REGISTRY:
        raise HTTPException(status_code=404, detail=f"Plugin '{name}' not found")
    plugin = PLUGIN_REGISTRY[name]
    try:
        if plugin["async"]:
            result = await plugin["handler"](**payload)
        else:
            result = plugin["handler"](**payload)
        return {"plugin": name, "result": result}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/ingest", response_model=IngestResponse)
async def ingest(
    file: UploadFile = File(...),
    collection_id: Optional[str] = "default",
    _=Depends(require_api_key),
):
    content = await file.read()
    if not content:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")
    if len(content) > settings.max_upload_bytes:
        raise HTTPException(
            status_code=413,
            detail=f"File is {len(content)} bytes; limit is {settings.max_upload_bytes} bytes.",
        )
    try:
        text = content.decode("utf-8", errors="replace")
        chunks = ingest_document(collection_id or "default", text, file.filename or "untitled")
        return IngestResponse(status="ok", message=f"Ingested {file.filename}", chunks=chunks)
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/query")
async def query(req: QueryRequest, _=Depends(require_api_key)):
    collection_id = req.collection_id or "default"
    sources = query_collection(collection_id, req.query, top_k=5)

    # Build context from retrieved chunks
    context_parts = []
    source_names = []
    for s in sources:
        context_parts.append(s["text"])
        if s["source"] not in source_names:
            source_names.append(s["source"])

    # Detect tool calls in query
    tools_used = []
    answer = ""

    # Check for calculator requests
    calc_match = re.search(r"calculate\s+(.+)", req.query, re.IGNORECASE)
    if calc_match:
        expr = calc_match.group(1).strip()
        result = calculator(expr)
        tools_used.append("calculator")
        answer = f"Calculation result: {result}"

    # Check for web search requests
    search_match = re.search(r"search\s+(?:for\s+)?(.+)", req.query, re.IGNORECASE)
    if search_match and not calc_match:
        search_query = search_match.group(1).strip()
        results = await web_search(search_query)
        tools_used.append("web_search")
        if results and "error" not in results[0]:
            snippets = [f"- {r['title']}: {r['snippet']}" for r in results]
            answer = "Search results:\n" + "\n".join(snippets)
        else:
            answer = f"Search failed: {results}"

    # Default: RAG + LLM
    if not answer:
        context = "\n\n".join(context_parts) if context_parts else "No relevant documents found."
        messages = [
            {"role": "system", "content": f"You are a helpful assistant. Use the following context to answer the question.\n\nContext:\n{context}"},
            {"role": "user", "content": req.query},
        ]
        try:
            answer = await llm_chat(messages)
        except ProviderError as e:
            raise HTTPException(status_code=502, detail=str(e))
        if sources:
            tools_used.append("rag_retrieval")

    return {
        "answer": answer,
        "sources": source_names,
        "tools_used": tools_used,
    }


@router.websocket("/chat/stream")
async def chat_stream(ws: WebSocket):
    if settings.api_key and ws.query_params.get("api_key") != settings.api_key:
        await ws.close(code=4401)
        return
    await ws.accept()
    try:
        while True:
            data = await ws.receive_text()
            msg = json.loads(data) if data.startswith("{") else {"query": data}
            query_text = msg.get("query", data)
            collection_id = msg.get("collection_id", "default")

            # Retrieve context
            sources = query_collection(collection_id, query_text, top_k=3)
            context = "\n\n".join(s["text"] for s in sources) if sources else "No relevant documents."

            messages = [
                {"role": "system", "content": f"You are a helpful assistant. Context:\n{context}"},
                {"role": "user", "content": query_text},
            ]

            # Stream response token by token (simulated for now)
            try:
                answer = await llm_chat(messages)
            except ProviderError as e:
                await ws.send_text(f"data: Error: {e}\n\n")
                await ws.send_text("data: [DONE]\n\n")
                continue
            # Send as chunks for streaming feel
            for i in range(0, len(answer), 20):
                chunk = answer[i : i + 20]
                await ws.send_text(f"data: {chunk}\n\n")
            await ws.send_text("data: [DONE]\n\n")
    except WebSocketDisconnect:
        return
    except Exception as e:
        await ws.send_text(f"data: Error: {e}\n\n")
        await ws.send_text("data: [DONE]\n\n")


# ---------- OpenAI-compatible API ----------
class ChatCompletionMessage(BaseModel):
    role: str
    content: str


class ChatCompletionRequest(BaseModel):
    model: Optional[str] = None
    messages: list[ChatCompletionMessage]
    temperature: Optional[float] = 0.7
    stream: Optional[bool] = False
    collection_id: Optional[str] = "default"


@router.post("/v1/chat/completions")
async def chat_completions(req: ChatCompletionRequest, _=Depends(require_api_key)):
    """OpenAI-compatible chat completions endpoint with optional RAG."""
    import time
    import uuid

    collection_id = req.collection_id or "default"
    last_user_msg = ""
    for m in reversed(req.messages):
        if m.role == "user":
            last_user_msg = m.content
            break

    # RAG retrieval
    sources = query_collection(collection_id, last_user_msg, top_k=3)
    context = "\n\n".join(s["text"] for s in sources) if sources else ""

    messages = [{"role": m.role, "content": m.content} for m in req.messages]
    if context and messages and messages[-1]["role"] == "user":
        messages[-1]["content"] = f"Context:\n{context}\n\nQuestion: {messages[-1]['content']}"

    try:
        answer = await llm_chat(messages, temperature=req.temperature or 0.7)
    except ProviderError as e:
        raise HTTPException(status_code=502, detail=str(e))

    return {
        "id": f"chatcmpl-{uuid.uuid4().hex[:12]}",
        "object": "chat.completion",
        "created": int(time.time()),
        "model": req.model or get_provider().model or settings.llm_model,
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": answer},
                "finish_reason": "stop",
            }
        ],
        "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0},
    }


@router.get("/v1/models")
async def list_models(_=Depends(require_api_key)):
    """OpenAI-compatible models listing."""
    return {
        "object": "list",
        "data": [{"id": get_provider().model or settings.llm_model, "object": "model", "owned_by": "brain-container"}],
    }


# ---------- Client config + QR pairing ----------

def _provider_info():
    try:
        provider = get_provider()
        return provider.name, provider.model, None
    except ProviderError as e:
        return settings.llm_provider, "", str(e)


@router.get("/config")
async def client_config(_=Depends(require_api_key)):
    """What the mobile Settings screen shows: real, server-sourced state."""
    name, model, error = _provider_info()
    return {
        "service": "brain-container-backend",
        "version": "0.4.0",
        "llm_provider": name,
        "model": model,
        "provider_error": error,
        "auth_enabled": bool(settings.api_key),
        "rag_backend": rag_backend_name(),
        "web_search_enabled": bool(settings.searxng_url),
        "max_upload_bytes": settings.max_upload_bytes,
        "features": {"qr_pairing": True, "document_upload": True, "chat_history": "on-device"},
    }


def _pairing_payload(request: Request, backend_url: Optional[str]) -> dict:
    """Payload a phone scans to connect. Contains the API key, so the
    endpoints serving it require the key: fetch the QR from a device you
    already trust, then scan it with the phone. Treat the QR like the key
    itself — anyone who scans it can use your brain."""
    url = (backend_url or settings.brain_public_url or str(request.base_url)).rstrip("/")
    if not (url.startswith("http://") or url.startswith("https://")):
        raise HTTPException(status_code=400, detail="backend_url must start with http:// or https://")
    return {
        "type": "brain-container-pairing",
        "version": 1,
        "backend_url": url,
        "api_key": settings.api_key,
    }


@router.get("/pairing")
async def pairing(request: Request, backend_url: Optional[str] = None, _=Depends(require_api_key)):
    return _pairing_payload(request, backend_url)


@router.get("/pairing/qr.svg")
async def pairing_qr(request: Request, backend_url: Optional[str] = None, _=Depends(require_api_key)):
    """QR code (SVG) encoding the pairing payload, for display on a trusted
    screen (dashboard/curl) and scanning with the mobile app."""
    import io

    import qrcode
    import qrcode.image.svg

    payload = json.dumps(_pairing_payload(request, backend_url), separators=(",", ":"))
    img = qrcode.make(payload, image_factory=qrcode.image.svg.SvgPathImage)
    buf = io.BytesIO()
    img.save(buf)
    return Response(
        content=buf.getvalue(),
        media_type="image/svg+xml",
        headers={"Cache-Control": "no-store"},
    )
