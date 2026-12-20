# TV PREMIUM FG Code — device-bound design

## Goal
Provide a private activation code for playlists the owner is authorized to use. A code is paired with one Android TV device. It is not a proxy for Drama Live's private API and does not unlock third-party paid content.

## Required server-side behavior
- Generate high-entropy, non-guessable activation codes; store only a keyed hash of each code.
- First successful activation atomically binds the code to one app-generated installation key/device public key.
- Subsequent activations from a different installation are rejected. Reinstallation recovery requires owner-controlled reset.
- Return only the playlist configuration assigned to that code, over HTTPS.
- Support revoke, rotate, expiry, rate limits, and audit events.
- Never commit playlist URLs, credentials, signing keys, or server secrets to this repository.

## Proposed API contract
- POST /v1/activate { code, installation_public_key } -> { access_token, expires_at, playlist_config }
- POST /v1/refresh { access_token, installation_signature } -> refreshed short-lived access token
- POST /v1/revoke (admin-authenticated) { code_id } -> { revoked: true }

The server must verify the installation signature on refresh. A plain Android device identifier is not a strong security boundary; use a per-installation key pair and Android Keystore where supported. The app should keep access tokens in secure storage, not SharedPreferences.

## App integration sequence
1. Add a server base URL from build-time configuration (never a secret).
2. Add a code-entry screen and activation client.
3. Generate/store an installation key pair in Android Keystore.
4. Activate once; persist the short-lived token securely.
5. Fetch the authorized M3U URL/config through the authenticated API and feed it into the existing playlist loader.
6. Add clear errors for invalid, expired, revoked, and already-paired codes.

## Deployment prerequisite
No backend or admin account currently exists in this repository. The API must be deployed and its owner-controlled admin secret configured before FG codes can be issued. Do not ship a fake/local-only code check as if it were secure.
