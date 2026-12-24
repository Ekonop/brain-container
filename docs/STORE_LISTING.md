# Store listing draft (Play + App Store)

## Title
Brain Container — Your Self-Hosted AI

## Short description (Play, ≤80 chars)
Chat with your own self-hosted AI brain. Your server, your documents, your key.

## Full description
Brain Container is a client for a chatbot brain that **you** run.

Deploy the brain in one container (Docker, Podman, or any Docker-API
runtime), connect this app to it, and chat. Upload your documents and get
answers that cite them. Bring your own model: your own Ollama, or a cloud
API key you control (Groq, OpenRouter, and other OpenAI-compatible
providers). No local model or GPU is required to get started — the brain
ships with a zero-setup demo provider so you can verify everything first.

**Private by architecture**
- No accounts, no analytics, no ads.
- Chats and documents go to *your* server, never to the developer.
- Chat history stays on your device.
- Pair by scanning your brain's QR code, or enter its URL + API key.

**How it works**
1. Run the brain: `docker compose up --build`
   (github.com/Ekonop/brain-container)
2. Connect the app over your LAN or a tunnel URL.
3. Chat, upload documents for cited answers, check provider/model in
   Settings.

You need a computer or server to run the brain; the app alone does not
host a model. For real answers, configure Ollama or a cloud provider key
in the brain — see the README.

## Keywords / tags
self-hosted, AI chat, LLM, RAG, Ollama, Docker, privacy, open source

## Screenshot shot-list (capture on a real device/emulator, dark theme)
1. Connect screen — onboarding steps + URL/key + Scan QR.
2. QR scan screen — camera view with pairing explanation.
3. Chat empty state — suggestions visible.
4. Chat with a cited RAG answer — sources line + tool chip visible.
5. Collections — upload in progress (progress bar) or ingested result card.
6. Settings — Connected, provider/model/auth/RAG rows.
7. (Optional) Chat offline banner — honest unreachable state + Retry.
Feature graphic: app icon on near-black (#0B0D10) with title text.
Icon: apps/mobile/assets/icon.png (512×512 export needed for Play).

## Reviewer notes pointer
See docs/REVIEWER_RUNBOOK.md — reviewer needs a demo brain URL + key in
Play Console "App access" instructions, because the app requires the
user's own server.
