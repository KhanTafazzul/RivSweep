# RivSweep Telemetry & Command Link Cipher Decision (Part F3)

## Current Wire Format (Preserved for Existing Hardware)
Both `esp32_firmware/include/crypto.h` and `flutter_app/lib/services/crypto_service.dart` currently use:
- **Cipher:** `AES-256-CBC` with `PKCS#7` padding (`16-byte` random IV prepended + ciphertext, Base64-encoded).
- **Plaintext Fallback:** Incoming JSON objects beginning with `{` are accepted in `crypto.h` during field recovery.

## Vulnerability Assessment (Why CBC Must Be Superseded)
1. **Unauthenticated Ciphertext (`F3`):** AES-256-CBC without an HMAC/tag provides confidentiality only — it does **not** detect bit-flipping or malleation on wireless packets (an attacker within Wi-Fi range could tamper with motor/mode bytes without key knowledge).
2. **Default Static Key Risk (`F2`):** Legacy factory builds ship with a shared default Wi-Fi password and PSK until provisioned over USB.

## Target AEAD Upgrade Decision: `AES-256-GCM` (with mbedTLS on ESP32)
We recommend **`AES-256-GCM`** over `AES-256-CBC`:
- **Hardware Support on ESP32 / ESP32-S3:** ESP32 silicon accelerates AES operations in hardware (`mbedtls/gcm.h`), matching current throughput with `12-byte` unique nonces and `16-byte` authentication tags (`GMAC`).
- **Flutter Compatibility:** Supported cleanly via Dart `cryptography` (`AesGcm.with256bits()`) or `pointycastle` without native C++ FFI dependencies.
- **Anti-Replay Nonce + Sequence:** Each packet carries `(12-byte nonce, uint32 seq)` verified strictly monotonically per session, rejecting spoofed, truncated, or replayed E-STOP/drive frames.

## Phased Hardware-Safe Rollout Plan
1. **GCS Phase (Current Build):**
   - Keeps `AES-256-CBC` wire compatibility so already-flashed field boats continue connecting without bricking.
   - Masks boat SoftAP passwords (`F1`), eliminates hardcoded secrets from user logs (`F4`), and generates unique per-boat AP credentials (`F2`) during USB provisioning.
2. **Firmware Handshake Phase (Next Breaking Protocol Bump):**
   - Add `"proto": 2` capability advertisement in ESP32 `/version` and WebSocket handshake.
   - Upgrade `crypto.h` to `mbedtls_gcm_context` (`AES-256-GCM`, 12-byte IV + 16-byte tag), disable plaintext JSON fallback in production, and require unique per-boat key provisioning via USB serial on first flash.
