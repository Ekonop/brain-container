# Privacy Policy — Brain Container

Last updated: 2026-12-25

Brain Container is a client for a chatbot "brain" that **you** run
(self-hosted, e.g. via Docker). The developer does not operate a server
for this app, and the app contains **no analytics, no ads, and no
accounts**.

## What data goes where

- **Chats and uploaded documents** are sent from the app to the brain
  server *you* configured (its URL and API key are stored only in your
  device's secure storage). The developer never receives them.
- **From your brain**, prompts go to whichever model provider *you*
  configured there:
  - `mock` — nowhere; answers are generated locally in the container.
  - `ollama` — your own Ollama instance, on your machine/network.
  - `openai_compatible` — the cloud provider whose API key you put in
    your brain's `.env` (e.g. Groq, OpenRouter). That provider's privacy
    policy applies to what your brain sends it.
- **Chat history** is stored only on your device (local database) and can
  be cleared in Settings or in the chat screen. It is never uploaded by
  the app; only the question you send goes to your brain.
- **Queued uploads**: if an upload fails, the app remembers the file's
  local path on-device so you can retry. The file itself is not copied
  anywhere by the app.
- **Camera** is used only to scan a pairing QR code shown by your brain.
  No photos are taken or stored.
- **Local network** access is used to reach your brain on your LAN.

## What the developer collects

Nothing. There is no developer-operated backend, account system,
analytics SDK, advertising SDK, or crash reporting in the app.

## Your control

- Disconnect in Settings removes the saved brain URL and API key from the
  device.
- Clear chat history in Settings or Chat removes on-device history.
- Documents indexed by your brain live in your container; delete the
  container/volume to remove them. With the default in-memory RAG store,
  indexed documents are lost when the brain restarts.
- Uninstalling the app removes its on-device data.

## Contact

Open an issue at https://github.com/Ekonop/brain-container/issues
