# ADR 0002: TLS Self-Signed Identities with SAS Pairing and Per-Peer Certificate Pinning

- **Status**: Accepted
- **Date**: 2026-12-13

## Context

MeshDrop operates offline on local networks where public Certificate Authorities (Let's Encrypt, WebPKI) cannot issue certificates for ephemeral private LAN IP addresses (`192.168.x.x`, `10.x.x.x`). Yet LAN traffic must be encrypted and authenticated to prevent eavesdropping and Man-in-the-Middle (MitM) attacks.

## Decision

1. Each device generates a persistent **ECDSA P-256** keypair and self-signed X.509 certificate on first launch.
2. Private keys are stored in OS-backed secure storage (`flutter_secure_storage`), never in SQLite.
3. All control and transfer traffic runs over **HTTPS (`HttpServer.bindSecure`)**.
4. Trust is established via **mutual 6-digit Short Authentication String (SAS)** confirmation bound to both peers' TLS certificate SHA-256 fingerprints and exchanged 128-bit nonces.
5. Once paired, outbound `HttpClient` connections strictly pin the peer's stored SHA-256 certificate DER fingerprint in `badCertificateCallback`. Any unexpected fingerprint change immediately aborts the connection (`PeerIdentityMismatchException`).

## Alternatives Considered

1. **Plain HTTP + custom AES-GCM application-layer encryption**: Rejected — reinventing TLS handshake/key-exchange is error-prone and violates the rule against custom crypto protocols.
2. **Trust-On-First-Use (TOFU) without user verification**: Rejected — vulnerable to active MitM during first connection on shared Wi-Fi.

## Consequences

- Standard TLS 1.2/1.3 encryption provided by BoringSSL inside Dart VM.
- Zero reliance on external CAs or internet access.
- Clear UX for pairing verification and immediate detection of key rotation or spoofing.
