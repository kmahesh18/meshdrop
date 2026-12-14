# MeshDrop Communication Protocol v1 (`PROTOCOL_V1`)

- **Protocol Version**: `1.0`
- **Status**: Implemented (Milestone 1)
- **Transport**: UDP Multicast (Discovery) + HTTPS/TLS 1.2+ (Control, Pairing, Transfers, Text)

---

## 1. Overview & Design Goals

MeshDrop Protocol v1 is an original, local-first, serverless peer-to-peer protocol designed for direct device-to-device discovery, verified trust establishment, streamed file transfers, and secure text sharing over a local area network (LAN).

Key properties:
- **Zero cloud / zero internet** dependency.
- **Untrusted discovery**: Discovery packets announce presence and certificate fingerprints, never trust.
- **Explicit mutual pairing**: 6-digit Short Authentication String (SAS) cryptographically bound to both peers' TLS certificates and random session nonces.
- **Strict certificate pinning**: Every post-pairing request verifies the peer's X.509 certificate DER SHA-256 fingerprint.
- **Streamed transfers**: Bounded-memory HTTP streaming with incremental SHA-256 verification and atomic file finalization.
- **Future extensibility**: Versioned `/api/v1/*` paths and capability flags allow future chunked/resumable transfers, clipboard sync, telemetry, and remote controls without breaking v1 peers.

---

## 2. Device Identity

Every MeshDrop installation generates a persistent cryptographic identity on first launch:
- **`deviceId`**: UUID v4 string (36 chars).
- **Key Pair**: ECDSA P-256 (`prime256v1`) private/public key pair.
- **Certificate**: Self-signed X.509v3 certificate (`CN=meshdrop-<deviceId>`, valid 10 years).
- **`fingerprint`**: Lowercase 64-character hex SHA-256 digest of the DER-encoded X.509 certificate.
- **Private Key Storage**: OS-backed secure storage (`flutter_secure_storage`) in normal mode; `0600` isolated file in `--data-dir` development/testing mode. Never stored in SQLite and never transmitted.

---

## 3. Discovery Transport

### 3.1 UDP Multicast (Primary)
- **Multicast Group**: `239.255.77.68` (`77, 68` = ASCII `'M', 'D'`)
- **Default Port**: `45873` (configurable via CLI `--port` / settings)
- **Announce Interval**: Every 3 seconds while visible (`discoveryVisible == true`), plus immediate burst on startup and manual refresh.
- **Peer Expiry TTL**: 15 seconds without an announcement removes the peer from the active nearby list.
- **Maximum Packet Size**: `2048` bytes (larger packets are dropped immediately).

#### Announcement Payload (UTF-8 JSON)
```json
{
  "type": "meshdrop.announce",
  "protocolVersion": "1.0",
  "deviceId": "550e8400-e29b-41d4-a716-446655440000",
  "displayName": "Mahesh's Vivobook",
  "platform": "linux",
  "deviceType": "laptop",
  "port": 45873,
  "fingerprint": "a3f1...64hexchars...",
  "capabilities": ["file_transfer_v1", "text_share_v1"],
  "nonce": "f9a1c2e4"
}
```

Validation rules:
- `type` MUST equal `"meshdrop.announce"`.
- `protocolVersion` MUST be a non-empty string starting with `"1."`.
- `deviceId` MUST be 8–64 safe characters and MUST NOT equal the local `deviceId` (self-filtering).
- `displayName` MUST be trimmed, non-empty, and `<= 64` characters.
- `port` MUST be in `1024..65535`.
- `fingerprint` MUST be a valid 64-character hex string.
- Malformed JSON or invalid fields are silently discarded and logged at `FINE` level.

### 3.2 Manual IP:Port Fallback
When multicast is blocked by a router/firewall, a user may enter `<ip>:<port>`. The client probes:
- `GET https://<ip>:<port>/api/v1/info`
- Returns the same identity metadata JSON alongside the live TLS certificate fingerprint observed on the connection.

---

## 4. Connection Establishment & Certificate Pinning

- Every peer listens on `0.0.0.0:<port>` using `HttpServer.bindSecure` with its persistent X.509 certificate and private key.
- Clients MUST NOT disable certificate validation globally.
- Every outbound `HttpClient` attaches a scoped `badCertificateCallback`:
  - Computes `observedFingerprint = sha256(cert.der).toHex()`.
  - **Discovery Probe / Pairing Request**: Captures `observedFingerprint` and binds it to the pairing session (must also match advertised fingerprint if present).
  - **Paired Operations (`/transfers/*`, `/text`)**: Compares `observedFingerprint` strictly against `trustedPeer.certFingerprint` from SQLite. If they differ, the callback returns `false`, the TLS handshake aborts, and the client raises `PeerIdentityMismatchException`.

---

## 5. Trust Establishment (Mutual 6-Digit SAS Pairing)

```mermaid
sequenceDiagram
    participant A as Initiator (Device A)
    participant B as Responder (Device B)

    A->>B: POST /api/v1/pair/request {deviceId, displayName, platform, fingerprintA, clientNonce}
    Note over A,B: TLS handshake exposes certB -> fingerprintB verified
    B->>A: 200 OK {sessionId, deviceId, displayName, platform, fingerprintB, serverNonce}
    Note over A: Compute SAS = 6_digits(SHA-256("meshdrop-pair-v1|" + sort(fpA, fpB) + "|" + clientNonce + "|" + serverNonce))
    Note over B: Compute identical 6-digit SAS
    Note over A,B: Both users compare 6-digit code & tap Confirm
    A->>B: POST /api/v1/pair/confirm {sessionId, deviceId, accepted: true}
    B-->>A: 200 OK {status: "paired"} (waits until User B confirms or rejects)
    Note over A,B: Both devices persist peer in trusted_devices table
```

### SAS Derivation Formula
```text
sorted = sortLexicographically([fingerprintA.toLowerCase(), fingerprintB.toLowerCase()])
material = "meshdrop-pair-v1|" + sorted[0] + "|" + sorted[1] + "|" + clientNonce + "|" + serverNonce
digest = SHA256(utf8(material))
codeInt = ((digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3]) & 0x7FFFFFFF
sas = (codeInt % 1000000).toString().padLeft(6, '0')
```

- Pairing request timeout: **60 seconds**.
- Both peers exchange their PEM-encoded X.509 certificates (`certPem`) during `/api/v1/pair/request` and verify `SHA-256(DER(certPem)) == fingerprint`.
- On `POST /api/v1/pair/confirm`, the initiator signs `"meshdrop-pair-confirm-v1|<sessionId>|<serverNonce>|<deviceId>|<accepted>"` using its ECDSA P-256 private key (`SHA-256/ECDSA`). The responder verifies this signature against the initiator's X.509 certificate public key before persisting trust.
- Either side rejecting returns `{"status": "rejected"}` and neither side persists trust.
- Revoking trust deletes the peer from `trusted_devices`; future transfer requests from that peer are rejected with `403 Forbidden`.

---

## 5.1 Mutual Authenticated Request Signing

Every post-pairing control request (`POST /api/v1/transfers/offer`, `POST /api/v1/text`) proves client private-key possession via four HTTP headers (while the server proves private-key possession via the pinned TLS handshake):

| Header | Description |
| :--- | :--- |
| `X-MeshDrop-Device-Id` | Sender's persistent `deviceId` |
| `X-MeshDrop-Timestamp` | UTC epoch milliseconds (validated within ±5 min skew) |
| `X-MeshDrop-Nonce` | 16-byte cryptographically random hex nonce (tracked in bounded anti-replay cache) |
| `X-MeshDrop-Signature` | Base64 DER ECDSA-SHA256 signature over `meshdrop-auth-v1|<METHOD>|<PATH>|<TIMESTAMP>|<NONCE>|<BODY_SHA256>` |

Requests lacking a valid signature bound to the persisted `trusted_devices.certPem` public key are rejected with `403 Forbidden`.

---

## 6. File Transfer Workflow

```mermaid
sequenceDiagram
    participant S as Sender (Trusted Peer)
    participant R as Receiver (Trusted Peer)

    S->>R: POST /api/v1/transfers/offer {transferId, senderDeviceId, senderFingerprint, files[]}
    Note over R: Verify sender is in trusted_devices & matches pinned fingerprint
    Note over R: Prompt user (sender, file count, total size, save dir)
    R-->>S: 200 OK {transferId, accepted: true, sessionToken}
    loop For each file
        S->>R: PUT /api/v1/transfers/{transferId}/files/{fileId} (Streamed bytes, Header: X-MeshDrop-Token)
        Note over R: Stream directly to .tmp file while computing SHA-256
        R-->>S: 200 OK {fileId, bytesReceived, sha256}
        S->>R: POST /api/v1/transfers/{transferId}/files/{fileId}/verify {sha256}
        Note over R: Verify byte count & SHA-256; atomic rename .tmp -> final safe filename
        R-->>S: 200 OK {fileId, status: "verified", savedPath}
    end
```

### 6.1 Endpoints & Payloads

#### `POST /api/v1/transfers/offer`
Request (max body: `64 KiB`):
```json
{
  "protocolVersion": "1.0",
  "transferId": "tr-uuid",
  "senderDeviceId": "550e8400-e29b-41d4-a716-446655440000",
  "senderDisplayName": "Mahesh's Vivobook",
  "senderFingerprint": "a3f1...64hex...",
  "files": [
    {
      "fileId": "f-1",
      "name": "architecture-notes.pdf",
      "sizeBytes": 1048576,
      "mimeType": "application/pdf"
    }
  ]
}
```
Response:
- `200 OK`: `{"transferId": "tr-uuid", "accepted": true, "sessionToken": "<random-32-byte-hex>"}`
- `200 OK` (declined): `{"transferId": "tr-uuid", "accepted": false, "reason": "declined_by_user"}`
- `403 Forbidden`: Sender is not a trusted peer or fingerprint mismatch.
- `503 Service Unavailable`: Receiver has disabled receiving (`receiveEnabled == false`).

#### `PUT /api/v1/transfers/{transferId}/files/{fileId}`
- Headers:
  - `X-MeshDrop-Token: <sessionToken>`
  - `Content-Type: application/octet-stream`
  - `Content-Length: <exact-sizeBytes>`
- Body: Raw file byte stream (no base64 overhead, bounded 64 KiB chunk streaming).
- Zero bytes are written until the transfer was explicitly accepted.
- Receiver writes to `<saveDir>/.meshdrop-part-<transferId>-<fileId>.tmp`.

#### `POST /api/v1/transfers/{transferId}/files/{fileId}/verify`
- Headers: `X-MeshDrop-Token: <sessionToken>`
- Body: `{"sha256": "<64-char-hex-digest>"}`
- Receiver checks:
  1. Exact received byte count equals offered `sizeBytes`.
  2. Computed SHA-256 matches sender's `sha256`.
  3. On match: atomically renames `.tmp` to sanitized, collision-free destination filename and responds `200 OK {"status": "verified", "savedName": "..."}`.
  4. On mismatch: deletes `.tmp` file and responds `422 Unprocessable Entity {"error": "integrity_mismatch"}`.

#### `POST /api/v1/transfers/{transferId}/cancel`
- Headers: `X-MeshDrop-Token: <sessionToken>`
- Immediately aborts any active upload/download, closes streams, deletes all `.tmp` files for `transferId`, and records the transfer as `cancelled`.

---

## 7. Secure Text Sharing

#### `POST /api/v1/text`
- Requires trusted peer (`senderDeviceId` + `senderFingerprint` verified against `trusted_devices`).
- Max body: `128 KiB`.
- Request:
```json
{
  "protocolVersion": "1.0",
  "messageId": "msg-uuid",
  "senderDeviceId": "550e8400-e29b-41d4-a716-446655440000",
  "senderDisplayName": "Mahesh's Vivobook",
  "senderFingerprint": "a3f1...64hex...",
  "text": "https://example.local/notes"
}
```
- Receiver displays the message in the UI with an explicit **Copy** button; never overwrites the system clipboard automatically.

---

## 8. Modular Ecosystem Endpoints (Phases 4 & 5)

All ecosystem endpoints require:
1. Pinned TLS verification against `trusted_devices.certFingerprint`.
2. Valid ECDSA-SHA256 signed request headers (`X-MeshDrop-Device-Id`, `Timestamp`, `Nonce`, `Signature`, with empty-body SHA-256 for `GET`).
3. Explicit per-peer capability authorization in `peer_permissions` (otherwise responds `403 Forbidden {"error": "permission_denied"}`).

### 8.1 `GET /api/v1/telemetry` (`device_telemetry_v1`)
Default permission for trusted peers: **Enabled** (revocable per peer).
Returns live local device telemetry JSON:
- `deviceId`, `displayName`, `platform`, `osVersion`, `batteryPercent`, `isCharging`, `batteryState`
- `storageUsedBytes`, `storageTotalBytes`, `memoryUsedBytes`, `memoryTotalBytes`, `uptimeSeconds`
- `networkType`, `networkName`, `cpuUsagePercent` (Linux), `temperatureCelsius` (Linux), `collectedAt`

### 8.2 `GET /api/v1/wellbeing` (`digital_wellbeing_v1`)
Default permission for trusted peers: **Disabled (explicit opt-in required)**.
Returns a `WellbeingSnapshot` JSON object containing:
- `deviceId`, `platform`, `source` (`android_usage_stats`, `activitywatch`, `gnome_idle_monitor`, `unavailable`)
- `permissionGranted`, `totalScreenTimeMs`, `unlockCount`, `topApps[]`, `dailyHistory[]`, `intervals[]`, `collectedAt`
- Remote clients merge `intervals[]` across devices using a deterministic sweep-line union (`ActivityIntervalMerger`) so simultaneous laptop + phone sessions are never double-counted.

### 8.3 `GET /api/v1/health` (`health_steps_v1`)
Default permission for trusted peers: **Disabled (explicit opt-in required)**.
Returns a `HealthSnapshot` JSON object containing:
- `deviceId`, `source` (`health_connect`, `step_counter_sensor`, `unavailable`)
- `healthConnectAvailable`, `permissionGranted`, `todaySteps`, `todayDistanceMeters`, `dailySteps[]`, `collectedAt`

---

## 9. Limits, Timeouts & Error Responses

| Parameter | Value |
| :--- | :--- |
| Max UDP discovery packet | `2,048 bytes` |
| Max JSON control request body | `65,536 bytes` (offers) / `131,072 bytes` (text) |
| Max files per transfer offer | `500` |
| Connect / probe timeout | `10 seconds` |
| Pairing user-decision timeout | `60 seconds` |
| Transfer approval timeout | `120 seconds` |
| Stream stall timeout | `30 seconds` |

Standard JSON error response:
```json
{
  "error": "code_string",
  "message": "Human-readable description"
}
```

Error codes: `invalid_request`, `untrusted_peer`, `identity_mismatch`, `permission_denied`, `capability_unavailable`, `receive_disabled`, `transfer_not_found`, `invalid_token`, `integrity_mismatch`, `storage_error`, `cancelled`, `timeout`.

---

## 10. Compatibility & Future Extensions

- Peers check `protocolVersion` major version (`1.x`). Unknown optional JSON fields MUST be ignored.
- Active v1 capabilities advertised in discovery and `/api/v1/info`:
  - `file_transfer_v1` (all platforms)
  - `text_share_v1` (all platforms)
  - `device_telemetry_v1` (Linux, Android)
  - `digital_wellbeing_v1` (Linux, Android)
  - `health_steps_v1` (Android)
- Planned capability identifiers for Phases 6–11:
  - `media_control_v1` & `notification_sync_v1` (Phase 6)
  - `dev_companion_v1` (Phase 7)
  - `chunked_resume_v2` (Phase 8 Rust/Tokio engine)
  - `folder_sync_v1` (Phase 9)
  - `remote_input_v1` (Phase 10)
  - `screen_share_v1` (Phase 11)
