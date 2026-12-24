# Reviewer demo-brain runbook

Play/App Store reviewers cannot run Docker. The app is useless without a
brain, so submission needs a hosted demo brain + credentials in the
review notes. This is a Vansh decision/action (hosting + key); exact steps:

## 1. Host a demo brain (any small VPS / free-tier container host)
```bash
git clone https://github.com/Ekonop/brain-container.git
cd brain-container
cp .env.example .env
# .env:
#   LLM_PROVIDER=openai_compatible
#   OPENAI_BASE_URL=https://api.groq.com/openai/v1
#   OPENAI_MODEL=llama-3.3-70b-versatile
#   OPENAI_API_KEY=<a dedicated free-tier Groq key, rate-limited>
#   API_KEY=<long random reviewer key: openssl rand -hex 24>
#   BRAIN_PUBLIC_URL=https://<demo-host>
docker compose up -d --build
curl https://<demo-host>/health   # expect status ok, provider openai_compatible
```
Put HTTPS in front (host's TLS or a tunnel). Do **not** reuse a personal
API key or a brain containing personal documents. Mock-provider fallback:
if the free-tier key is exhausted, set `LLM_PROVIDER=mock` — reviewers can
still verify connect/chat/upload/citations, answers will say they are mock.

## 2. Seed it
Upload 1–2 harmless sample docs so RAG citations work:
```bash
curl -X POST https://<demo-host>/ingest -H "X-API-Key: <reviewer key>" \
  -F file=@README.md
```

## 3. Play Console → App content → App access
Select "All or some functionality is restricted" and add instructions:
> This app is a client for a self-hosted server. For review, connect to
> our demo brain: URL https://<demo-host>, API key <reviewer key>.
> Or tap "Scan QR Code" and scan the QR in the attached instructions.
> Then chat, and upload a text file in Collections to see cited answers.
> No account is required; the key only accesses the demo server.

## 4. After review
Rotate/revoke the reviewer API key and the provider key, or keep the demo
brain running with rate limits if it doubles as a public demo. Never ship
the reviewer key inside the app.
