# RivSweep GCS & Firmware Documentation Index

Welcome to the official documentation hub for **RivSweep**, an offline-first autonomous surface vessel (ASV) catamaran and cross-platform Ground Control Station (GCS). Every guide here maps directly to the current `v1.5.5` firmware (`esp32_firmware/`) and Flutter GCS (`flutter_app/`).

---

## Documentation Directory

| Guide | Audience | Summary |
| :--- | :--- | :--- |
| [**Operator User Manual**](USER_MANUAL.md) | Operators & Field Pilots | First-time launch, 3-step Boat Wi-Fi setup, DRIVE controls (`ARM` & dead-man safety), MISSION planning, LOGS & Pre-Launch Readiness, and FIRMWARE tabs. |
| [**How Everything Works (Architecture)**](HOW_IT_WORKS.md) | Engineers & Integrators | End-to-end data flow, failsafe timers, Water-Only A\* river routing, 2-stage offline RTH, real sensor presence probing, WMM2025 compass fusion, and GLSL optical Liquid Glass rendering. |
| [**Firmware Editions Comparison (Standard vs 4" vs 7")**](FIRMWARE_EDITIONS.md) | Builders & Flashers | Complete breakdown of the 3 firmware editions (`Standard ESP32`, `4" Touch Display`, `7" Touch Display`), supported LCD/touch drivers, `I2C`/PSRAM auto-detection, double-tap Contact card, and chip compatibility. |
| [**USB Flashing & Wireless OTA Guide**](FLASHING_AND_OTA_GUIDE.md) | Operators & Technicians | `BoardDetectorService` USB auto-detection, Left-Hand USB Glass Popup, `esptool v5` flashing, NVS boat/owner provisioning, rollback, offline caching, and wireless `/ota` updates. |
| [**Hardware Wiring & GPIO Reference**](HARDWARE_WIRING.md) | Hardware Engineers | Chip-safe GPIO pinout tables for `ESP32`, `ESP32-S3`, `ESP32-C3`, `ESP32-S2`, and `ESP32-C6`, BTS7960 20 kHz PWM drivers, 3S battery divider, NTC thermistor, LDR, and SPI/RGB display connections. |
| [**Troubleshooting & Safety Recovery**](TROUBLESHOOTING.md) | Operators & Technicians | Step-by-step recovery for `NO IMU` / `No sensor`, 4" display profile mismatches, `esptool` flash sync issues, Wi-Fi SSID pre-flight blocks, and failsafe state recovery. |
| [**Security & Link Cipher Decision (Part F3)**](SECURITY_CIPHER_DECISION.md) | Security Reviewers | Assessment of `AES-256-CBC` wire compatibility, per-boat credential hygiene, and the phased migration roadmap to authenticated `AES-256-GCM`. |

---

## Quick Version Context (`v1.5.5`)

- **GCS Application Version:** `1.5.5+10` (Windows, Android, Linux, macOS, Web)
- **ESP32 Boat Firmware Version:** `1.0.0` (built across all 5 SoC families + `4"` / `7"` touch display targets)
- **Primary Transport:** Local SoftAP Wi-Fi (`192.168.4.1`, WebSocket port `81`, HTTP OTA port `80`) & `115200` baud USB Serial JSON bridge
