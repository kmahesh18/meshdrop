# Phase 9 — Personalized Local AI Assistant Architecture & Benchmark Plan

## 1. Design Principles (Non-Negotiable)
- **Zero Cloud / Zero Mandatory APIs**: Operates 100% locally without OpenAI, Anthropic, Gemini API keys, Firebase, or user accounts.
- **No Large Model Bundled in APK**: Keeps the Android APK lean; models are downloaded optionally by the user with pre-flight free-storage checks and SHA-256 verification.
- **Strict Privacy Isolation**:
  - Health metrics, personal notes, and notification contents are **excluded from AI context by default** (`allowHealthContext = false`, `allowNotesContext = false`, `allowNotificationsContext = false`).
  - User-controlled personal memories (`ai_memories` table) can be viewed or deleted individually at any time.
  - Structured tool calls use deterministic Dart application logic with explicit user confirmation before persisting changes.
  - **No unrestricted shell execution** is ever exposed to the assistant.
  - **Ollama is NEVER exposed to LAN** — desktop inference connects strictly to `http://127.0.0.1:11434`.

---

## 2. Four-Tier Replaceable `LocalAiProvider` Architecture

Implemented in [`lib/core/ai/local_ai_service.dart`](../../lib/core/ai/local_ai_service.dart):

1. **Tier 0 — Deterministic Local Command Engine (Always Available, 0 MB model)**:
   - Works instantaneously with zero RAM/model overhead on both Android and Linux.
   - Supports English and Telugu command patterns (`add task`, `create goal`, `note`, `remind me ... in Xm`, `summarize my day`, `device status`, `how many steps`, `టాస్క్`, `సారాంశం`, `అడుగులు`).
   - Produces schema-validated `ProposedAssistantAction` objects requiring explicit UI confirmation.
2. **Tier 1 — Desktop Local Inference (`OllamaLoopbackProvider` / `llama.cpp`)**:
   - Connects strictly to `127.0.0.1:11434/api/generate` on Ubuntu/Windows laptops (16 GB RAM).
   - Model name is user-configurable (default target: `qwen2.5:1.5b` or `gemma3:4b` depending on benchmark).
3. **Tier 2 — Authorized Laptop-Assisted Inference (`POST /api/v1/ai/complete`)**:
   - Allows the 3.5 GB RAM Android 15 phone to delegate heavier LLM prompts to the user's 16 GB RAM laptop over MeshDrop's existing **pinned TLS 1.3 + ECDSA-SHA256 signed HTTP** transport.
   - Gated by explicit per-peer `local_ai_assist_v1` permission (default **OFF**).
4. **Tier 3 — Optional On-Device Android Runtime (Planned FFI/JNI Extension)**:
   - **Candidate A: `llama.cpp` (`llama_cpp_dart` / native FFI C ABI)** — Best open-source GGUF compatibility (Q4_K_M / Q3_K_M), cross-platform across Android ARM64, Linux x64, and Windows x64, MIT license.
   - **Candidate B: Google `LiteRT-LM` (MediaPipe LLM Inference API)** — Strong Android GPU/NPU delegate performance for Gemma 2B/3-1B `.task` bundles, Android-focused.

---

## 3. Target Hardware & Candidate Model Benchmark Plan

Hardware under test:
- **Android 15 Smartphone (`2508CPC2BI`, ARM64, 3.5 GB RAM, 43.6 GB free)**: Tight RAM ceiling requires <= 1.2 GB peak RSS models so Android LMKD does not kill the app.
- **Ubuntu 26.04 Laptop (Intel 13th Gen + Iris Xe, 16 GB RAM)**: Comfortably runs 1.5B–4B Q4_K_M quantized models at interactive token speeds.

### Candidate Quantized Models to Benchmark Before Selecting a Default

| Model | Quantization | Download Size | Target Device | English / Telugu | Planned Metrics |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `Qwen2.5-0.5B-Instruct` | `Q4_K_M` GGUF | ~395 MB | Android 3.5 GB RAM | Good EN / Basic TE | TTFT, tok/s, Peak RSS, Tool JSON validity |
| `Gemma-3-1B-IT` | `Q4_K_M` GGUF / LiteRT | ~720 MB | Android & Laptop | Strong EN / Strong TE | TTFT, tok/s, Peak RSS, Thermal delta |
| `Qwen2.5-1.5B-Instruct` | `Q4_K_M` GGUF | ~1.05 GB | Laptop (Ollama) | Strong EN / Good TE | TTFT, tok/s, Peak RSS, Summary quality |
| `Gemma-3-4B-IT` | `Q4_K_M` GGUF | ~2.5 GB | Laptop (Ollama) | Excellent EN + TE | TTFT, tok/s, Peak RSS, Laptop-assisted latency |

### Model Download & Integrity Protocol (Before Adding On-Device Downloads)
1. Check `StatFs` / `df` free storage >= `2.0x modelSizeBytes`.
2. Stream download to `<dataDir>/models/.tmp-<modelId>` with pause/cancel support.
3. Verify exact SHA-256 digest against pinned manifest hash before atomic rename.
4. Expose one-tap **Delete Model** in Assistant settings to reclaim disk space immediately.
