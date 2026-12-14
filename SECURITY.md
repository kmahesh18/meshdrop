# Security Policy

## Threat Model

MeshDrop is designed for **local area network (LAN)** peer-to-peer communication without cloud intermediaries. Our security model assumes:

1. **The local network may be untrusted or shared** (e.g., campus Wi-Fi, coffee shop, shared home router).
2. **Discovery announcements are untrusted input** and can be spoofed or malformed.
3. **Peer trust must be explicitly verified** via out-of-band confirmation (6-digit SAS bound to TLS certificate fingerprints) and pinned on subsequent connections.
4. **File writes are dangerous** if filenames are not sanitized, paths are not confined to the save directory, or receiver consent is bypassed.

## Core Security Controls

- All control and transfer traffic uses **TLS (HTTPS)** with per-device ECDSA P-256 keys and self-signed X.509 certificates.
- Global certificate validation bypass is **never** used. Every outbound connection verifies the peer certificate's SHA-256 DER fingerprint.
- Unexpected certificate changes on a previously trusted peer immediately abort the connection.
- Private keys are stored in OS-backed secure storage (`flutter_secure_storage`), never in the SQLite database.
- Incoming files are streamed to temporary files, verified via SHA-256 and exact byte counts, and atomically renamed only after verification succeeds.

## Reporting a Vulnerability

If you discover a security vulnerability in MeshDrop, please do **not** open a public issue with exploit details. Instead, contact the maintainer (Mahesh Kumar Kolli, `@kmahesh18`) privately via GitHub Security Advisories or direct email so the issue can be investigated and patched responsibly.
