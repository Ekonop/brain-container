# Play Console — Data Safety draft answers

Draft for Vansh to enter in Play Console (App content → Data safety).
Based on the app as built 2026-12-25: no developer server, no analytics,
no ads, no accounts. Re-check if that ever changes.

## Does your app collect or share any of the required user data types?

**No** — the developer collects nothing. User content (chat messages,
uploaded documents) is sent to a server the *user* operates and
configured themselves, and from there optionally to a model provider the
user chose with their own API key. This is user-directed transfer to the
user's own infrastructure, not collection by the developer.

If Play review pushes back, the fallback declaration is:
- Data types: Messages (other in-app messages), Files and docs
- Collected: Yes · Shared: Yes (with the user's chosen provider)
- Purpose: App functionality
- Optional: Yes (only when the user connects their brain and sends)
- Encrypted in transit: Depends on the user's brain URL (HTTPS tunnel =
  yes; plain HTTP on LAN = no). Do not claim encryption unconditionally.
- Deletion: users can clear on-device history and delete their container.

## Other answers

- Account creation: **None** (no accounts; the API key is for the user's
  own server and is stored on-device in secure storage).
- Data deletion mechanism: in-app clear-history + disconnect; uninstall
  removes on-device data. No developer-held data exists to delete.
- Security practices: data is not collected by the developer; the app
  supports HTTPS endpoints and stores credentials in platform secure
  storage (Android Keystore / iOS Keychain via flutter_secure_storage).
- Ads: none. Target audience: not directed at children.
- Permissions to declare/explain:
  - `CAMERA` — scan pairing QR only (mobile_scanner).
  - `INTERNET` — reach the user's brain.
  - Cleartext HTTP is permitted for LAN brains (network security config);
    explain in review notes: self-hosted server on the user's LAN often
    has no TLS; HTTPS tunnel URLs are supported and recommended remotely.
