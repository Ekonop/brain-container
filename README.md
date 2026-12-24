# 🧠 Brain Container

**Your own chatbot brain, in one container.** Deploy the brain with Docker
(or any Docker-API runtime — Docker Desktop, Podman, [Kiri](https://runkiri.com)),
then connect the Android/iOS app to it. Your documents and chats live in
*your* container; the model can be your own Ollama or a cloud API key you
control. **No local model or GPU is required.**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Quick start (5 minutes)

Prerequisite: Docker + Compose (or Kiri/Podman — the Compose file is plain
Docker-API, nothing runtime-specific).

```bash
git clone https://github.com/Ekonop/brain-container.git
cd brain-container
docker compose up --build
```

That's it. The brain is at `http://localhost:8000` running the **mock
provider** — a demo provider that echoes with your documents' context, so
you can verify everything with zero model, key, or GPU:

```bash
curl localhost:8000/health
curl -X POST localhost:8000/query -H 'Content-Type: application/json' \
  -d '{"query": "hello brain"}'
```

### Get real answers (pick one)

Copy `.env.example` to `.env`, then either:

**A. Cloud API with your own key** (easiest; Groq has a free tier):

```bash
# .env
LLM_PROVIDER=openai_compatible
OPENAI_BASE_URL=https://api.groq.com/openai/v1
OPENAI_MODEL=llama-3.3-70b-versatile
OPENAI_API_KEY=<your key>
API_KEY=<long random value: openssl rand -hex 24>
```

OpenRouter, DeepSeek, Gemini's OpenAI-compatibility layer, etc. work the
same way — just change base URL, model, and key.

**B. Your own Ollama** (model runs on your machine, not in the container):

```bash
ollama pull llama3.2
# .env
LLM_PROVIDER=ollama
OLLAMA_BASE_URL=http://host.docker.internal:11434/v1
OLLAMA_MODEL=llama3.2
API_KEY=<long random value>
```

Then `docker compose up -d` again.

> **Set `API_KEY`** before exposing the brain beyond localhost (LAN or
> tunnel). Empty means auth is disabled — fine for a local demo, not for
> anything reachable by others. Clients send it as the `X-API-Key` header.

### Connect the app

```bash
cd apps/mobile
flutter run            # Android/iOS; applicationId dev.ekonop.braincontainer
```

On the connect screen enter the brain URL — your computer's **LAN IP**
(e.g. `http://192.168.1.10:8000`; on a phone, `localhost` is the phone) or
a tunnel URL (e.g. `cloudflared tunnel --url http://localhost:8000`) — plus
the `API_KEY` if you set one. The app probes `/health` and validates the
key before saving, and tells you plainly if it can't reach the brain.
Or tap **Scan QR Code** and scan the QR your brain serves at
`GET /pairing/qr.svg` (authenticated; set `BRAIN_PUBLIC_URL` to the
LAN/tunnel URL your phone should use — see docs/QR_PAIRING.md).

## What's inside

```
brain-container/
├── docker-compose.yml      # the brain, one service (start here)
├── docker/                 # full stack: + dashboard/SearXNG/llama.cpp (profiles)
├── apps/
│   ├── backend/            # FastAPI brain: chat, RAG, plugins, OpenAI-compat API
│   ├── mobile/             # Flutter client (Android + iOS)
│   ├── dashboard/          # Next.js web dashboard (optional)
│   └── kaggle-tpu/         # legacy Kaggle TPU inference server
└── .env.example            # every setting, documented
```

- **Providers** (`LLM_PROVIDER`): `mock` (default demo), `ollama`,
  `openai_compatible` (any OpenAI-compatible endpoint + your key), plus
  legacy `llamacpp`, `deepseek`, `tpu`. Provider failures return HTTP 502
  with the reason — never a fake answer.
- **RAG**: upload documents (`POST /ingest`), ask questions (`POST /query`)
  and get cited sources. Default store is a built-in keyword index (no
  embedding model, no downloads). `RAG_BACKEND=chroma` switches to
  ChromaDB vector search (build with `apps/backend/requirements-rag.txt`;
  its default embedder downloads a model on first use).
- **Plugins**: calculator (safe AST eval) and web search (only if you set
  `SEARXNG_URL`; the full-stack compose can run SearXNG for you).
- **OpenAI-compatible API**: `POST /v1/chat/completions`, `GET /v1/models`,
  RAG-enhanced. WebSocket chat at `/chat/stream` (pass `?api_key=` when
  auth is on).

### Full stack (optional)

```bash
docker compose -f docker/docker-compose.yml --profile full up --build
# brain :8000, dashboard :3000, SearXNG :8081
# --profile local-llm additionally starts llama.cpp (needs a GGUF in
# docker/models/ and hardware to run it; not required for anything above)
```

## Environment

See [`.env.example`](.env.example) — it's the source of truth. Highlights:

| Variable | Default | Meaning |
|----------|---------|---------|
| `API_KEY` | *(empty = auth off)* | Brain API key (`X-API-Key`) |
| `LLM_PROVIDER` | `mock` | mock / ollama / openai_compatible / llamacpp / deepseek / tpu |
| `OLLAMA_BASE_URL` / `OLLAMA_MODEL` | host.docker.internal:11434/v1 / llama3.2 | Your Ollama |
| `OPENAI_BASE_URL` / `OPENAI_MODEL` / `OPENAI_API_KEY` | Groq URL / llama-3.3-70b / *(empty)* | Cloud provider, your key |
| `RAG_BACKEND` | `memory` | memory / chroma |
| `SEARXNG_URL` | *(empty = search off)* | SearXNG instance for web search |

## Privacy

Chats and documents go to **your** brain container. From there, prompts go
to whichever provider *you* configured: nowhere (mock), your own Ollama
(stays on your machine), or your cloud provider under your key (their
privacy policy applies). The mobile app has no analytics, ads, or accounts;
it stores only the brain URL + API key in secure storage. For Play Store
Data Safety: declare that user content is sent to the user's own server /
chosen provider, not collected by the developer.

## Development

```bash
# Backend (mock provider; no model needed)
cd apps/backend && pip install -r requirements-dev.txt && python -m pytest tests -q
uvicorn app.main:app --reload --port 8000

# Mobile
cd apps/mobile && flutter pub get && flutter analyze && flutter test
flutter build appbundle --release   # Android AAB (see signing note below)
```

**Android signing:** copy `apps/mobile/android/key.properties.example` to
`key.properties` (gitignored) with your upload keystore. Without it, release
builds are debug-signed for local testing and cannot go to Play. CI builds
the AAB on every push/PR and uses release signing when the
`ANDROID_KEYSTORE_*` repo secrets are set.

## Honest status

| Component | Status |
|-----------|--------|
| Brain (Docker, mock/ollama/cloud providers) | ✅ Working, tested |
| RAG (keyword default, Chroma optional) | ✅ Working, tested |
| Android app (connect/chat/collections/settings) | ✅ Builds (AAB), tests pass |
| iOS app | ⚠️ Project generated, not built in CI (needs macOS/signing) |
| Web dashboard | ⚠️ Present, optional; not part of the MVP path |
| WebRTC P2P | 🚧 Signaling stub on backend; removed from app until real |
| QR pairing | ✅ Implemented: brain serves authenticated `/pairing/qr.svg`, app scans + probes before saving (docs/QR_PAIRING.md) |
| Kaggle TPU provider | 🗄️ Legacy; kept working, not the default path |
