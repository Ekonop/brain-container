# QR pairing — implemented

End-to-end as of 2026-12-25 (backend + mobile), replacing the old
placeholder dialog.

## Flow
1. On a device you already trust, fetch the QR from your brain:
   `GET /pairing/qr.svg` with header `X-API-Key: <your key>`
   (e.g. `curl -H "X-API-Key: $KEY" http://192.168.1.10:8000/pairing/qr.svg -o pairing.svg`,
   open the SVG full-screen). `GET /pairing` returns the same payload as JSON.
2. In the app: Connect → **Scan QR Code** (camera permission asked once).
3. The app validates the payload, probes `/health`, validates the key
   against `/providers`, and only then saves the connection — exactly like
   manual entry. A bad/unreachable brain shows the same plain-language error.

## Payload
```json
{"type":"brain-container-pairing","version":1,
 "backend_url":"http://192.168.1.10:8000","api_key":"<brain API_KEY>"}
```
`backend_url` comes from `?backend_url=` on the request, else
`BRAIN_PUBLIC_URL` in the brain's `.env`, else the request's Host. Set
`BRAIN_PUBLIC_URL` to the LAN IP or tunnel URL your phone should use —
`localhost` in a QR is useless to a phone.

## Security
- Both endpoints require the API key when auth is enabled (401/403
  otherwise) — an unauthenticated stranger cannot mint a pairing code.
- The QR **contains the API key**: anyone who scans it can use your brain.
  Treat it like a password; don't post screenshots. Rotate `API_KEY` if
  one leaks.
- With auth disabled (empty `API_KEY`, local demo), the payload's key is
  empty and anyone on the network can already use the brain — set a key
  before LAN/tunnel exposure.
- Camera is used only for scanning; no images are stored or sent.
