# 07 — TLS, Self-Signed Certificates & SAS Device Pairing

## What It Does & Why It Was Selected
Public Certificate Authorities cannot issue TLS certificates for private LAN IPs (`192.168.1.x`). MeshDrop therefore gives every device a persistent **ECDSA P-256** key pair and self-signed **X.509** certificate, and replaces CA-based trust with **human-verified SAS pairing + strict certificate pinning**.

## How It Works in MeshDrop
1. **Identity** (`lib/core/security/device_identity_service.dart`): Generates ECDSA `prime256v1` keys and a 10-year self-signed X.509 cert once; computes `fingerprint = SHA-256(cert.der)`.
2. **SAS Pairing** (`lib/core/networking/pairing_service.dart`): Both peers exchange 128-bit random nonces over TLS and compute a 6-digit Short Authentication String from `SHA-256("meshdrop-pair-v1|" + sort(fpA, fpB) + "|" + clientNonce + "|" + serverNonce)`. Because both TLS fingerprints are hashed into the SAS, an active MitM substituting certificates causes mismatched 6-digit codes.
3. **Strict Pinning** (`lib/core/networking/pinned_http_client.dart`): Every post-pairing request validates `SHA-256(cert.der) == trustedPeer.certFingerprint` inside `badCertificateCallback`. Any mismatch immediately aborts the connection and throws `PeerIdentityMismatchException`.

## Key Source Files
- `lib/core/security/device_identity_service.dart`
- `lib/core/networking/pinned_http_client.dart`
- `lib/core/networking/pairing_service.dart`
- `test/core/networking/two_peer_integration_test.dart` (impostor cert mismatch test)

## Common Mistakes
- Returning `true` unconditionally in `badCertificateCallback` (completely defeats TLS authentication!).
- Storing private keys in unencrypted SQLite tables instead of OS secure storage.

## Interview Q&A
- **Q: Why include both random nonces AND both certificate fingerprints in the SAS derivation?**
  - **A**: Binding both fingerprints defeats Man-in-the-Middle attacks; binding both nonces prevents replay or pre-computation of pairing sessions.

## Hands-On Exercise
Read the `detects unexpected peer certificate change` test in `test/core/networking/two_peer_integration_test.dart` and trace how `PinnedClientHandle.getMismatchException()` surfaces the exact exception to the caller.
