# RivSweep GCS: Autonomous Catamaran River-Cleaning Ecosystem

<p align="center">
  <img src="design/logos/logo-white-bg.svg" alt="RivSweep Logo" width="160" height="160"/>
</p>

<p align="center">
  <b>Production-Grade Autonomous Surface Vessel (ASV) & Responsive Ground Control Station</b><br/>
  <i>Engineered for offline-first autonomous river cleaning, plastic debris recovery, and environmental water quality mapping.</i>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="License: GPL v3"/></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.41+-02569B?logo=flutter&logoColor=white" alt="Flutter"/></a>
  <a href="https://www.espressif.com/"><img src="https://img.shields.io/badge/ESP32-FreeRTOS-E7352C?logo=espressif&logoColor=white" alt="ESP32 FreeRTOS"/></a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20Android%20%7C%20Web-blueviolet.svg" alt="Platform"/>
  <img src="https://img.shields.io/badge/Security-AES--256--CBC%20(GCM%20v2%20roadmap)-green.svg" alt="Security"/>
  <img src="https://img.shields.io/badge/Tests-51%2F51%20(8%20Suites)-brightgreen.svg" alt="Tests"/>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/PRs-Welcome-brightgreen.svg" alt="PRs Welcome"/></a>
</p>

<p align="center">
  <code>autonomous-surface-vessel</code> • <code>river-cleaning</code> • <code>robotics</code> • <code>esp32</code> • <code>flutter-desktop</code> • <code>freertos</code> • <code>water-quality</code> • <code>offline-first</code> • <code>ground-control-station</code> • <code>apple-liquid-glass</code>
</p>

---

## 🎬 RivSweep GCS — Launch Film Showcase

<p align="center">
  <a href="design/media/rivsweep-launch.mp4" title="Click to watch full 70s 1080p 60fps launch video with audio">
    <img src="design/media/rivsweep-launch-preview.webp" alt="RivSweep GCS Launch Video Preview — Windows Desktop, Android Tablet & Phone" width="920"/>
  </a>
  <br/>
  <sub>
    <b>Liquid Glass Cross-Platform GCS</b> (Windows Desktop • Android Tablet • Android Phone) • River-Aware A* Routing • Dual-Thumb Orbs • USB Auto-Flash &amp; Wireless Wi-Fi OTA
  </sub>
  <br/><br/>
  <a href="design/media/rivsweep-launch.mp4">
    <img src="https://img.shields.io/badge/%E2%96%B6%20Watch%20Full%2070s%20Launch%20Video-1080p%20%40%2060fps%20(with%20Audio)-38BDF8?style=for-the-badge" alt="Watch Full 70s Launch Video"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/raw/main/design/media/rivsweep-launch.mp4">
    <img src="https://img.shields.io/badge/Download-MP4%20(8.2%20MB)-30D158?style=for-the-badge" alt="Download MP4"/>
  </a>
</p>

<details>
<summary>Direct HTML5 Video Player (supported in local Markdown viewers &amp; compatible browsers)</summary>

<p align="center">
  <video src="design/media/rivsweep-launch.mp4" poster="design/media/rivsweep-launch-poster.jpg" controls preload="metadata" width="920">
    Your Markdown viewer does not support inline HTML5 video. <a href="design/media/rivsweep-launch.mp4">Open <code>rivsweep-launch.mp4</code> directly</a>.
  </video>
</p>

</details>

---

## 🚀 Releases & Downloads

<p align="center">
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Android.apk">
    <img src="https://img.shields.io/badge/Download%20Android%20APK-v1.5.5%20(.apk)-30D158?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Windows-Portable-x64.zip">
    <img src="https://img.shields.io/badge/Download%20Windows-v1.5.5%20(.zip)-38BDF8?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Portable ZIP"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Linux-x64.tar.gz">
    <img src="https://img.shields.io/badge/Download%20Linux%20x64-v1.5.5%20(.tar.gz)-F59E0B?style=for-the-badge&logo=linux&logoColor=white" alt="Download Linux x64"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-macOS.zip">
    <img src="https://img.shields.io/badge/Download%20macOS-v1.5.5%20(.zip)-94A3B8?style=for-the-badge&logo=apple&logoColor=white" alt="Download macOS"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/latest">
    <img src="https://img.shields.io/badge/GitHub%20Releases-All%20OS%20%26%205%20ESP32%20Chips-0F172A?style=for-the-badge&logo=github&logoColor=white" alt="All GitHub Releases"/>
  </a>
</p>

| Version | Release Highlights | Windows | Linux / macOS / Web | Android APK | ESP32 Firmware |
| :--- | :--- | :---: | :---: | :---: | :---: |
| **`v1.5.5`** <br/>*(Latest)* | • **Real Apple Optical Liquid Glass Shader & Live Map Tracking:** Custom GLSL refraction (`apple_liquid_glass.frag` + `liquid_glass_renderer`) with noticeable center dome magnification + `> 3×` stronger border/corner refraction and live pan/zoom/tile tracking (`GlassBackdropHost`); zero fake white/light-blue border paint lines<br/>• **Single Centered Desktop Window & Transparent Opening:** Direct `1280×760` launch without a `460×300` loading box or second splash route<br/>• **Full Tablet UI/UX & Anti-Slop Overhaul (`T0.1–T0.7`, `H1–P3`):** Unified offline `Inter` / `JetBrains Mono` theme, High-Brightness Daylight mode, 3-step Connection stepper, masked privacy & CSV log scrubbing, and sticky Hold-to-Flash bar | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Windows.exe) | [Linux tar.gz](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Linux-x64.tar.gz)<br/>[macOS Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-macOS.zip)<br/>[Web Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Web.zip) | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/RivSweep-GCS-Android.apk) | [ESP32](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32-factory.bin) • [S3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32s3-factory.bin)<br/>[C3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32c3-factory.bin) • [S2](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32s2-factory.bin) • [C6](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32c6-factory.bin)<br/>[S3-4"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32s3-4inch-factory.bin) • [4"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32-4inch-factory.bin)<br/>[S3-7"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32s3-7inch-factory.bin) • [7"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.5/rivsweep-esp32-7inch-factory.bin) |
| **`v1.5.0`** | • **Safety Gating, Compass Fusion & 4"/7" Multi-Board Touch Displays:** Explicit `ARM` + `500 ms` dead-man failsafe, SSID pre-flight, offline river map + `(0, 0)` guard, bare-board `No sensor` detection (`imu_ok`/`gps_ok`/`batt_ok`/`temp_ok`/`turb_ok`), WMM2025 compass/heading fusion, inline `FIRMWARE` dock, Android sticky fullscreen, and double-tap Owner Contact view | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Windows.exe) | [Linux tar.gz](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Linux-x64.tar.gz)<br/>[macOS Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-macOS.zip)<br/>[Web Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Web.zip) | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [ESP32](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32-factory.bin) • [S3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s3-factory.bin)<br/>[C3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32c3-factory.bin) • [S2](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s2-factory.bin) • [C6](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32c6-factory.bin)<br/>[S3-4"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s3-4inch-factory.bin) • [4"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32-4inch-factory.bin)<br/>[S3-7"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s3-7inch-factory.bin) • [7"](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32-7inch-factory.bin) |
| **`v1.4.2`** | • Full 5-chip ESP32 binaries + Windows packages *(CI Android APK superseded by `v1.5.0`)* | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.4.2/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.4.2/RivSweep-GCS-Windows.exe) | — | [Use v1.5.0 APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [All 5 Chips](https://github.com/KhanTafazzul/RivSweep/releases/tag/v1.4.2) |
| **`v1.3.1`** | • ESP32 USB variant detector + Windows serial bridge & Android manifest updater *(CI APK superseded by `v1.5.0`)* | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/RivSweep-GCS-Windows.exe) | — | [Use v1.5.0 APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/rivsweep-esp32-ota.bin) |
| **`v1.2.0`** | • 2.0m A* Water-Only River Routing (Theta* pruning, strict <= 28 WPs)<br/>• Apple Liquid Glass material (`0x520E131B` obsidian cool base, sigma 26 blur)<br/>• Vector Catamaran marker with conveyor chevrons & 38° radar cone | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/rivsweep-esp32-ota.bin) |
| **`v1.1.0`** | • AES-256-CBC WebSocket encryption, offline SQLite + CSV export, 100m safety envelope | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/rivsweep-esp32-ota.bin) |
| **`v1.0.0`** | • Initial autonomous catamaran & GCS release (FreeRTOS, 20kHz PWM, MPU-6050 PID) | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/rivsweep-esp32-ota.bin) |

### ✨ What's New Since `v1.2.0` (`v1.2.0` → `v1.5.5`)
1. **New OS Targets (Linux, macOS & Web):** Added native Linux desktop (`flutter_app/linux/` → `RivSweep-GCS-Linux-x64.tar.gz`), macOS desktop (`flutter_app/macos/` → `RivSweep-GCS-macOS.zip`), and static Web (`RivSweep-GCS-Web.zip`) builds alongside Windows and Android.
2. **All 5 ESP32 Chip Families + 4"/7" Touch Display Targets:** Expanded PlatformIO (`esp32_firmware/platformio.ini`) & CI release assets to `esp32dev`, `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, and `esp32c6` (`-factory.bin` & `-ota.bin`), plus 4-inch & 7-inch touch display targets (`esp32_display_4inch`, `esp32s3_display_4inch`, `esp32_display_7inch`, `esp32s3_display_7inch`) with runtime multi-board I2C/PSRAM auto-detection and a manual **Display Board Profile** selector (`DisplayProfileSelector`).
3. **Real Sensor Presence Gating & Offline Map Resilience (`esp32_firmware/` + `flutter_app/`):** Added hardware presence & noise checks in `sensors.h` (`imu_ok`, `gps_ok`, `batt_ok`, `temp_ok`, `turb_ok`, `sensor_err`) so unconnected boards report `No sensor` / `NO SENSOR` instead of random numbers (note: I2C MPU-6050 presence is probed on boot and re-checked periodically, so hot-plugging an unplugged IMU requires a board reboot); guarded unfixed `(0, 0)` GPS packets so the offline Gomti River map (`RiverRouterService.kDefaultGomtiRiverPolygon`) and 100m geofence never jump to `(0, 0)`.
4. **Safety-Critical Gating, ARM Step & Compass Heading Fusion (Parts A–H):** Added GCS-side explicit `ARM` / `DISARM` + `500 ms` dead-man joystick failsafe (paired with ESP32 `5000 ms` heartbeat timeout), single-source `DISCONNECTED → SEARCHING → CONNECTING → CONNECTED → LOST` state machine, SSID-gated boat connection (`WifiSsidService`), `E-STOP (all motors)`, hold-to-confirm (`RELEASE ANCHOR`, `RTH`, `FLASH`), WMM2025 compass/heading fusion (`CompassHeadingMath`), inline `FIRMWARE` panel, Android sticky immersive fullscreen, and side-by-side Drive compass + ARM controls.
5. **Automatic ESP32 Board Variant Detection + Left-Hand USB Popup:** Added `BoardDetectorService` (`esptool v5` `flash-id` probing on Windows `VID_303A` + UART bridges every 2s), `UsbEsp32SlidePopup` (`UPDATE FIRMWARE`, `REINSTALL`, `USE OLDER CODE (ROLLBACK)`, in-place `RETRY FLASH`, inline `Standard` / `4" Touch` / `7" Touch` edition switch, and `DisplayProfileSelector`), `ChipVariantSelector`, and 1-click cross-platform app self-updater (`AppSelfUpdateService`).
6. **Onboard 4"/7" Touch Telemetry UI (`display_ui.h`) & Double-Tap Owner Contact Card:** Displays real sensor health tiles, connection/sensor error readouts, and opens the Owner Contact & Boat Profile view on **double-tap anywhere** on the screen, synchronized via NVS (`provision_boat`).

---

### 📚 Complete Documentation (`docs/`)

| Guide | Who It Is For | Summary |
| :--- | :--- | :--- |
| **[Documentation Hub](docs/README.md)** | Everyone | Full guide index & quick navigation by task |
| **[Operator User Manual](docs/USER_MANUAL.md)** | Boat Operators | Step-by-step connection, ARM/disarm, Drive, Mission, Logs & emergency recovery |
| **[How Everything Works](docs/HOW_IT_WORKS.md)** | Engineers & Reviewers | Split-brain architecture, connection FSM, A*/Theta* routing, WMM2025 heading, dual failsafes & shader pipeline |
| **[Firmware Editions Comparison](docs/FIRMWARE_EDITIONS.md)** | Builders & Buyers | Exact differences between Standard ESP32, 4" Touch Display (`5` profiles), and 7" Touch Display builds |
| **[USB Auto-Flashing & OTA Guide](docs/FLASHING_AND_OTA_GUIDE.md)** | Installers & Field Techs | Plug-and-play USB `esptool v5` popup, wireless `/ota` updates, offline cache & rollback |
| **[Hardware Wiring & GPIO Reference](docs/HARDWARE_WIRING.md)** | Hardware Builders | Chip-by-chip pinouts (ESP32 / S3 / C3 / S2 / C6), BTS7960, sensors, battery divider & display wiring |
| **[Troubleshooting & Recovery](docs/TROUBLESHOOTING.md)** | Field Support | Diagnostic playbooks for USB detection, phantom sensor alerts, black display, Wi-Fi join & OTA |
| **[Security Cipher Decision](docs/SECURITY_CIPHER_DECISION.md)** | Security Reviewers | AES-256-CBC analysis and AES-256-GCM migration plan |

---

## 1. System Overview & Architecture

RivSweep is a complete, offline-first autonomous river-cleaning catamaran ecosystem designed to operate in challenging waterway environments without requiring cellular coverage or cloud infrastructure. The system utilizes a **Split-Brain Architectural Division** between the ESP32 real-time hardware controller and the cross-platform Flutter Ground Control Station (GCS).

```
                      +------------------------------------------+
                      |         ESP32 ONBOARD FIRMWARE           |
                      |  (Wi-Fi SoftAP: RiverBoat_Network:81)    |
                      +------------------------------------------+
                         |                                    ^
        Telemetry Stream |                                    | Navigation & Drive Commands
        (1Hz / 0.2Hz Eco)|                                    | (Manual, GOTO, Conveyor, Trim)
        AES-256-CBC JSON |                                    | AES-256-CBC JSON
                         v                                    |
                      +------------------------------------------+
                      |        RIVSWEEP GCS (FLUTTER APP)        |
                      |  (Computer / Android Tablet / Phone)     |
                      +------------------------------------------+
```

### Architectural Division

| Layer | Host | Exact Responsibilities |
| :--- | :--- | :--- |
| **Hardware Reflexes & Failsafes** | **ESP32 Controller** (`esp32_firmware/`) | FreeRTOS execution across ESP32 / S3 / C3 / S2 / C6 (plus 4"/7" LovyanGFX touch panels); 20 kHz ultrasonic motor PWM; hardware presence/noise verification (`sensors.h`) for NEO-6M GPS, MPU-6050 6-DOF IMU, analog Turbidity, 100k/20k battery divider, LDR twilight sensor, and 10k NTC heatsink thermistor; GCS-enforced ARM + `500 ms` dead-man failsafe paired with `5000 ms` ESP32 heartbeat timeout; PID heading-hold; motor trim balancing; >70°C thermal throttling; auto-headlights & brake lights; PID jam-clearing auto-reverse; 3.0m parking anchor; 30s signal-loss loiter; and Two-Stage Offline Recovery (`BRIDGE_30S` + `RIVER_ROUTE`). |
| **Mission Brain & Visual UI** | **RivSweep GCS** (`flutter_app/`) | 100% full-bleed edge-to-edge interactive river map (`flutter_map` v8) with offline river silhouette fallback; Water-Droplet Apple Liquid Glass (`LiquidGlassLens`, `apple_liquid_glass.frag` optical refraction + `RivSweepTheme`); 3-tier responsive shell (`DRIVE \| MISSION \| LOGS \| FIRMWARE`); SSID-gated Boat Wi-Fi link & USB `BoardDetectorService`; WMM2025 compass/heading fusion (`CompassHeadingMath`); operator device GPS tracking; 100m safety envelope toggle; 2.0m A* + 1.0m Theta* `<= 28` WP river routing; `0.85m` coverage pattern sweep; virtual geofence; turbidity heatmap; river flow vectors; PNR battery ring; and SQLite + operator audit log + CSV export. |

---

## 2. Workspace Directory Structure

```
.
├── README.md                                  # System Architecture, Protocols & Master Guide
├── CHANGELOG.md                               # Versioned release notes & fix ID log (Parts A-H)
├── CONTRIBUTING.md                            # Contribution workflow, hardware safety & code rules
├── docs/
│   ├── README.md                              # Documentation hub & quick navigation index
│   ├── USER_MANUAL.md                         # Operator manual (Drive, Mission, Logs, Firmware, Emergency)
│   ├── HOW_IT_WORKS.md                        # End-to-end architecture, routing, safety & shader internals
│   ├── FIRMWARE_EDITIONS.md                   # Standard ESP32 vs 4" Touch vs 7" Touch comparison
│   ├── FLASHING_AND_OTA_GUIDE.md              # USB auto-detect, esptool v5 popup, Wi-Fi OTA & rollbacks
│   ├── HARDWARE_WIRING.md                     # Chip-by-chip GPIO pinouts, BTS7960, sensors & displays
│   ├── TROUBLESHOOTING.md                     # Field diagnostics & recovery playbooks
│   └── SECURITY_CIPHER_DECISION.md            # AES-256-CBC -> AES-256-GCM cipher roadmap
├── design/
│   └── logos/                                 # Vector assets, audit reports & app icon masters
│       ├── concept-c-symbol.svg               # Master Concept C symbol
│       ├── logo-white-bg.svg                  # Production logo with solid white background
│       └── logo-white-bg.png                  # 512x512 high-resolution render
├── esp32_firmware/                            # ESP32 C++ Embedded Firmware
│   ├── platformio.ini                         # PlatformIO 5-chip + 4"/7" display environments
│   ├── include/
│   │   ├── config.h                           # Chip-aware pinouts, PWM timers, network & NVS
│   │   ├── crypto.h                           # Hardware AES-256-CBC encryption engine
│   │   ├── display_ui.h                       # LovyanGFX 4"/7" multi-board touch telemetry UI
│   │   ├── navigation.h                       # PID heading-hold, two-stage RTH & jam logic
│   │   └── sensors.h                          # GPS, MPU-6050, NTC & hardware presence checks
│   ├── scripts/
│   │   └── build_ota_assets.py                # Merged factory + OTA binary generator (all targets)
│   ├── src/
│   │   └── main.cpp                           # Dual-core FreeRTOS tasks, WS & HTTP OTA server
│   └── README.md                              # Firmware wiring diagram & flashing guide
└── flutter_app/                               # Cross-Platform Flutter GCS Application
    ├── pubspec.yaml                           # Flutter packages & registered asset bundles
    ├── analysis_options.yaml                  # Flutter linter rules
    ├── README.md                              # Flutter architecture & operation guide
    ├── assets/
    │   └── logo/                              # Multi-resolution in-app brand badges
    ├── android/                               # Android native project, immersive mode & mipmaps
    ├── linux/                                 # Linux GTK3 desktop runner & desktop entry
    ├── macos/                                 # macOS desktop runner & entitlements
    ├── windows/                               # Windows runner, native main.cpp & esptool tools
    ├── web/                                   # PWA manifest, favicon & icons
    ├── test/
    │   ├── board_detector_and_usb_popup_test.dart
    │   ├── debug_black_screen_test.dart
    │   ├── debug_user_flow_test.dart
    │   ├── liquid_glass_ui_audit_test.dart
    │   ├── ota_and_release_test.dart
    │   ├── responsive_layout_test.dart        # Multi-viewport (Phone/Tablet/PC) overflow tests
    │   ├── river_router_service_test.dart     # A* + Theta* <= 28 WP & Gomti bend tests
    │   └── safety_compass_and_state_test.dart # Parts A-D safety gating, compass & bare-board tests
    └── lib/
        ├── main.dart                          # App entry point, SQLite & global USB slide popup
        ├── models/
        │   ├── telemetry.dart                 # Telemetry packet, sensor health & chip identity
        │   ├── mission_waypoint.dart          # Coverage pattern waypoint model
        │   └── flow_vector.dart               # River drift vector model
        ├── services/
        │   ├── app_self_update_service.dart   # Cross-platform SemVer app self-updater
        │   ├── board_detector_service.dart    # Windows USB VID/PID & esptool flash-id probe
        │   ├── compass_heading_service.dart   # CompassHeadingMath IMU/COG fusion + WMM2025 declination
        │   ├── crypto_service.dart            # AES-256-CBC encrypt/decrypt matching ESP32
        │   ├── database_service.dart          # SQLite telemetry, action logs & CSV export
        │   ├── demo_service.dart              # Offline UI Preview simulation in Dart
        │   ├── device_location_service.dart   # Laptop/Mobile operator GPS tracking
        │   ├── github_release_service.dart    # Multi-chip GitHub Release & display profile catalog
        │   ├── river_router_service.dart      # 2.0m A* + Theta* river channel routing (<= 28 WPs)
        │   ├── serial_service.dart              # USB serial console & NVS provisioning transport
        │   ├── usb_flash_service.dart           # Variant-aware esptool v5 USB & OTA flash runner
        │   ├── websocket_service.dart         # WebSocket client & single-source link state
        │   ├── wifi_ota_service.dart            # Port 80 HTTP firmware OTA uploader
        │   └── wifi_ssid_service.dart         # Boat Wi-Fi SSID pre-flight verification
        ├── providers/
        │   ├── boat_provider.dart             # ARM/dead-man state, link state, trim & provisioning
        │   └── mission_provider.dart          # Coverage pattern, geofence, 100m limit & layers
        ├── widgets/
        │   ├── liquid_glass.dart              # Water-Droplet Apple Liquid Glass components
        │   ├── glass_control_dock.dart        # 4-tab dock (DRIVE, MISSION, LOGS, FIRMWARE)
        │   ├── hud_pills.dart                 # Top HUD pills, E-STOP, connection & update badges
        │   ├── catamaran_marker.dart          # Vector catamaran marker & 3-state heading stick
        │   ├── chip_variant_selector.dart     # Inline chip variant & 4" display board selectors
        │   ├── firmware_update_section.dart   # Compact inline firmware & USB update block
        │   ├── first_run_setup_dialog.dart    # Initial guided USB/boat provisioning dialog
        │   ├── usb_esp32_slide_popup.dart     # Left-hand slide-in USB flash & rollback overlay
        │   ├── joystick_pad.dart              # Virtual glass joystick with dead-man failsafe
        │   └── map_view.dart                  # 4-way map tiles, offline river polygon & overlays
        └── screens/
            ├── home_screen.dart               # 3-tier responsive shell (>=960, 600-960, <600)
            ├── splash_screen.dart             # Branded launch transition
            ├── desktop_layout.dart            # Computer full-bleed map + floating glass dock
            ├── tablet_layout.dart             # Tablet full-bleed map + collapsible inspector
            ├── mobile_layout.dart             # Phone full-bleed map + draggable glass sheet
            ├── connection_page.dart           # Boat Wi-Fi pre-flight & settings / owner profile
            ├── esp_firmware_center_page.dart  # Inline FIRMWARE panel (USB/OTA + display selector)
            ├── operator_guide_page.dart       # In-app field operator guide
            └── rth_route_test_page.dart       # Disarmed RTH river-channel route visualizer
```

---

## 3. Physical Boat & Pin Map Specifications

- **Hull Geometry**: Twin 6-inch PVC pontoons (1.2m length, 0.65m center-to-center spacing).
- **Front Sifting Conveyor**: 0.85m sweeping width extending 1 inch beyond each pontoon for maximum surface skim.
- **Differential Propulsion**: Dual rear paddle wheels driven by 12V high-torque DC motors through BTS7960 43A H-bridges at 20 kHz ultrasonic PWM (eliminating audible motor whine).

| Peripheral | Component | ESP32 GPIO | Description & Hardware Configuration |
| :--- | :--- | :--- | :--- |
| **Left Motor (RPWM)** | BTS7960 Driver | **GPIO 32** | Forward PWM (20 kHz, 8-bit, Timer Channel 0) |
| **Left Motor (LPWM)** | BTS7960 Driver | **GPIO 33** | Reverse PWM (20 kHz, 8-bit, Timer Channel 1) |
| **Right Motor (RPWM)** | BTS7960 Driver | **GPIO 25** | Forward PWM (20 kHz, 8-bit, Timer Channel 2) |
| **Right Motor (LPWM)** | BTS7960 Driver | **GPIO 26** | Reverse PWM (20 kHz, 8-bit, Timer Channel 3) |
| **Conveyor FWD** | DC Motor Driver | **GPIO 27** | Forward conveyor collection sweep |
| **Conveyor REV** | DC Motor Driver | **GPIO 14** | Reverse conveyor debris eject |
| **GPS RX** | NEO-6M | **GPIO 16** | Connects to NEO-6M TX (UART1, 9600 baud) |
| **GPS TX** | NEO-6M | **GPIO 17** | Connects to NEO-6M RX (UART1, 9600 baud) |
| **I2C SDA** | MPU-6050 (0x68) | **GPIO 21** | 6-DOF IMU Yaw heading & angular rate |
| **I2C SCL** | MPU-6050 (0x68) | **GPIO 22** | I2C Clock line (400 kHz Fast Mode) |
| **Turbidity Sensor** | Analog Turbidity | **GPIO 34** | 0 - 3.3V mapped to 0 - 100 NTU (ADC1 CH6) |
| **Battery Divider** | 100k / 20k Resistors | **GPIO 35** | 3S LiPo (10.5V - 12.6V, 6:1 divider ratio) |
| **Light Sensor (LDR)**| Photoresistor | **GPIO 36** | Twilight/night auto-headlight trigger |
| **BTS7960 Heatsink** | 10k NTC Thermistor | **GPIO 39** | Steinhart-Hart (>70°C thermal throttle) |
| **Auto-Headlights** | White High-Flux LEDs | **GPIO 4** | MOSFET Gate / Relay driver |
| **Rear Brake Lights** | Red High-Flux LEDs | **GPIO 2** | Active during STOP, reverse & disconnect hazard |

---

## 4. Cryptographic Security Contract (AES-256-CBC)

All control commands and telemetry packets transmitted over the Wi-Fi WebSocket link are protected by hardware-accelerated **AES-256-CBC encryption**.

```text
32-Byte Pre-Shared Key (PSK):
Configured per fleet via NVS (`aes_psk`) / `esp32_firmware/include/config.h` (rotate default fallback before field deployment).
```

### End-to-End Cryptographic Flow

1. **Plaintext JSON**: UTF-8 serialized command or telemetry dictionary.
2. **Cryptographic IV Generation**: Fresh 16-byte cryptographically secure random IV generated per frame (`esp_fill_random()` on ESP32, `IV.fromSecureRandom(16)` in Flutter).
3. **PKCS7 Padding**: Aligns message to 16-byte block boundaries.
4. **AES-256-CBC Encryption**: Encrypted using hardware-accelerated `mbedtls/aes.h` on ESP32 and `pointycastle/encrypt` in Flutter.
5. **Payload Assembly**: `[ 16-Byte Initialization Vector ] + [ Ciphertext ]`.
6. **Transport Encoding**: Base64 encoded and transmitted as a WebSocket text frame.

> [!NOTE]
> For bench debugging or protocol inspection, encryption can be toggled on/off on the fly from the GCS **Boat Wi-Fi / Connection Settings** drawer or by setting `#define DEFAULT_ENABLE_CRYPTO false` in `esp32_firmware/include/config.h`. See [`docs/SECURITY_CIPHER_DECISION.md`](docs/SECURITY_CIPHER_DECISION.md) for the authenticated `AES-256-GCM` v2 migration roadmap.

---

## 5. JSON WebSocket Protocol Specification

### Ground Control Station -> Boat Commands

| Command | JSON Payload | Description |
| :--- | :--- | :--- |
| **Manual Drive** | `{"cmd":"manual","left":180,"right":180}` | Direct differential PWM (`-255` to `+255`; gated by GCS `ARM` + `500 ms` dead-man). |
| **Joystick Vector Drive** | `{"cmd":"drive","x":0.0,"y":0.8}` | Normalized differential vector drive (`-1.0` to `+1.0`). |
| **Heartbeat Ping** | `{"cmd":"ping"}` | Resets firmware `5000 ms` signal-loss loiter timer. |
| **Conveyor Control** | `{"cmd":"conveyor","state":1}` | `1` = FORWARD, `0` = STOP, `-1` = REVERSE. |
| **Mode Switch** | `{"cmd":"mode","value":"MANUAL"}` | `MANUAL`, `ANCHOR`, `RTH`, `STOP`. |
| **Goto Waypoint** | `{"cmd":"goto","lat":26.8598,"lng":80.9542}` | Commands boat to navigate to coordinate. |
| **Set Home Dock** | `{"cmd":"set_home","lat":26.8592,"lng":80.9535}` | Updates Return-to-Home target dock. |
| **100m Safety Limit**| `{"cmd":"set_limits","enabled":true,"max_dist_m":100.0}` | Enables/disables boundary envelope. |
| **Reverse Route Sync**| `{"cmd":"sync_rth_route","seq":14,"pts":[[26.8598,80.9542],[26.8595,80.9538],[26.8592,80.9535]]}` | Syncs computed curved river reverse route (`<= 28` waypoints). |
| **Headlights** | `{"cmd":"headlights","mode":"AUTO"}` | `AUTO` (LDR hysteresis), `ON`, or `OFF`. |
| **Eco Mode** | `{"cmd":"eco","enabled":true}` | `true` = 0.2 Hz telemetry, `false` = 1.0 Hz. |
| **Motor Trim** | `{"cmd":"set_trim","left":1.0,"right":0.92}` | Differential motor power balance scaling. |
| **Provision Boat** | `{"cmd":"provision_boat","boat_name":"RivSweep-01","pass":"...","display_profile":"auto"}` | Persists boat identity, Wi-Fi password, owner info & 4" display driver into NVS. |
| **Display Profile** | `{"cmd":"set_display_profile","display_profile":"guition_4848s040"}` | Switches onboard 4" panel driver (`auto`, `guition_4848s040`, `makerfabs_4inch`, `waveshare_43_rgb`, `wt32_sc01_plus`, `spi_st7796`). |
| **Emergency STOP** | `{"cmd":"mode","value":"STOP"}` | Immediately cuts all motor PWM and stops conveyor (GCS also disarms `ARM`). |

### Boat -> Ground Control Station Telemetry (1Hz / 0.2Hz Eco)

```json
{
  "boat_name": "RivSweep-01",
  "lat": 26.859542,
  "lng": 80.953812,
  "gps_fix": true,
  "yaw": 133.8,
  "speed": 0.84,
  "turbidity": 18.4,
  "battery_pct": 74.0,
  "battery_v": 11.82,
  "driver_temp": 42.6,
  "thermal_throttle": false,
  "headlights": false,
  "brakelights": false,
  "conveyor": 1,
  "mode": "MANUAL",
  "drifting": false,
  "jam_clearing": false,
  "trim_l": 1.0,
  "trim_r": 1.0,
  "imu_ok": true,
  "gps_ok": true,
  "batt_ok": true,
  "temp_ok": true,
  "turb_ok": true,
  "sensor_err": "NONE",
  "display_profile": "auto",
  "display_driver": "Guition 4848S040 RGB",
  "rth_seq": 14,
  "rth_stage": "IDLE",
  "rth_wp_idx": 0,
  "rth_wp_total": 3,
  "dist_home": 38.4,
  "max_dist_m": 100.0,
  "limit_enabled": true,
  "limit_triggered": false,
  "fw_ver": "1.0.0",
  "chip": "esp32s3",
  "variant": "ESP32-S3 (QFN56)",
  "rev": 2,
  "flash_mb": 8
}
```

---

## 6. Two-Stage Offline Recovery & Safety Envelope

Operating on winding rivers with high riverbanks introduces signal occlusion risks. RivSweep implements a **Two-Stage Fail-Safe Recovery** state machine:

```
[NORMAL FLIGHT] ---> (Signal Loss > 5s) ---> [STAGE 0: LOITER HOLD (30s)]
                                                       |
                                           (Timeout > 30s Reached)
                                                       v
                                            [STAGE 1: BRIDGE_30S]
                                        (Backtracks High-Density GPS)
                                                       |
                                            (Breadcrumbs Exhausted)
                                                       v
                                            [STAGE 2: RIVER_ROUTE]
                                        (Follows Synced Curved Channel)
                                                       |
                                             (Arrival < 1.5m Home)
                                                       v
                                            [PARKING ANCHOR HOLD]
```

1. **Stage 0: Loiter Hold (30s)**:
   - When the GCS WebSocket heartbeat drops for $>5\text{s}$, the boat throttles down and holds its current position using PID station-keeping for 30 seconds.
2. **Stage 1: Breadcrumb Bridge (`BRIDGE_30S`)**:
   - If the connection is not restored within 30 seconds, the boat activates `BRIDGE_30S`, reversing along its last 30 seconds of high-density GPS+compass breadcrumbs to escape local dead ends, bridges, or overhanging trees.
3. **Stage 2: Shortest-Path River Water Route (`RIVER_ROUTE`)**:
   - The boat engages deterministic shortest-path water waypoints synced from GCS:
     - **2.0m Fine Grid A* Search**: True Euclidean edge weights with a $2.5\text{m}$ riverbank safety buffer and zero centerline bulge, hugging inner curves on 90° bends.
     - **Theta* / Line-of-Sight String-Pulling**: 1.0m segment sampling eliminates all stairstep wobbles and guarantees straight river stretches have only **2 waypoints** (no 664-waypoint bloat).
     - **Curve-Only Adaptive Smoothing**: Only inserts intermediate nodes on bends $> 15^\circ$ spaced at 8–12m, strictly capped at $\le 28$ waypoints for microcontroller RAM safety.
4. **Strict 100m Safety Envelope**:
   - The GCS features a **Home-Screen-Only 100m Limit Toggle**. When active, if the boat crosses the 100m radius from the Home Dock, the boat automatically anchors and initiates RTH return.

---

## 7. Water-Droplet Apple Liquid Glass Visual System & 3-Tier UI

The RivSweep GCS interface is built with an edge-to-edge live map canvas (**100% viewport**) and layered floating, translucent **Water-Droplet Apple Liquid Glass** panels (`LiquidGlassLens`, `LiquidGlassOrb`, `LiquidGlassButton`, `LiquidGlassHoldButton`):

- **Liquid Glass Surface Material (`flutter_app/lib/widgets/liquid_glass.dart`)**:
  - `BackdropFilter` crystal blur (`sigma: 6.0` on floating pills/orbs; `sigma: 12.0` on frosted docks, sheets & dialogs).
  - Ultra-clear crystal lens tints (`glassSmokedDark: Color(0x160A131F)`, `glassCrystalOrb: Color(0x1CFFFFFF)`) over deep midnight river backing (`#060B12`).
  - Prismatic specular rim lighting (`topLeft` 91% white catchlight $\to$ sky-cyan refraction `#7DD3FC` $\to$ 65% white caustic bounce).
  - Concentric corner radii: `26px` outer panels, `16px` inner cards, `999px` capsules.
  - Emil Kowalski button feedback: `140ms` press feedback with haptic feedback and hold-to-confirm gating (`~1.5s`) on critical marine actions (`RELEASE ANCHOR`, `RTH`, `FLASH`).
  - `FontFeature.tabularFigures()` on all telemetry numbers to prevent layout jitter.

- **Vector Catamaran, Compass Heading Stick & Home Dock Markers**:
  - **Top-Down Hydrodynamic Catamaran**: `172x184` painted canvas (`CatamaranMapMarker`) with twin pontoons, directional conveyor chevrons (animated only when live & active), glowing status core LED, paddle wake, 38° forward radar sight-cone, volumetric headlights, and a 3-state fused compass heading stick (green live / amber turning / grey stale age or `"No sensor"`).
  - **Shortest-Arc Yaw Rotation**: Continuous $((\text{target} - \text{current} + 540) \pmod{360}) - 180$ shortest-path interpolation with WMM2025 declination correction (`CompassHeadingMath`), eliminating $359^\circ \to 0^\circ$ wrap glitches.
  - **Home Dock Pad**: Rendered underneath the boat marker layer, plus offline Gomti River channel silhouette (`RiverRouterService.kDefaultGomtiRiverPolygon`) when internet map tiles are unavailable.

### 3-Tier Responsive Layouts

1. **Computer / Desktop (`width >= 960dp`)**:
   - Full-bleed map with floating top command bar (`height: 60px`), WMM2025 map compass & 4-way map tile orb stack, and global left-hand slide-in USB ESP32 popup (`UsbEsp32SlidePopup`).
   - Floating right glass control dock with sliding tabs (`DRIVE` | `MISSION` | `LOGS` | `FIRMWARE`).
   - Keyboard driving: `W/A/S/D` or Arrow keys (when `ARMED`), `Space` for `E-STOP (all motors)`, `R` for RTH, and `M` to cycle map styles.
2. **Android Tablet (`600dp <= width < 960dp`)**:
   - Immersive edge-to-edge sticky fullscreen (`MainActivity.kt`), compact top telemetry bar, and floating navigation rail (`DRIVE` | `MISSION` | `LOGS` | `FIRMWARE`).
   - Collapsible right inspector with inline `FIRMWARE` panel and side-by-side Drive Compass + `ARM` button.
   - Bottom-left glass joystick (dead-man failsafe) + bottom-right map compass & tile switcher orb stack.
3. **Android Phone (`width < 600dp`)**:
   - Full-bleed map with two stacked glass capsules, bottom thumb joystick, and draggable Liquid Glass sheet (`14%`, `48%`, `86%` snap points) with $\ge 52\text{dp}$ touch targets.

### Multi-Mode Map Visualization Layers

- **4-Way Map Tile Switcher**:
  1. **True Dark (Default)**: OpenStreetMap wrapped in `invert + 180° hue rotation` color filter (matte dark land, deep teal water, muted foliage).
  2. **Classic Dark**: Standard RGB-inverted night map.
  3. **Daylight**: Unfiltered OpenStreetMap for high outdoor sun glare.
  4. **Satellite**: Esri World Imagery for real riverbank and obstacle inspection.
- **Layers**: Water Quality Turbidity Heatmap, River Flow Vectors (drift speed & bearing), Point-of-No-Return (PNR) dynamic battery ring, and Operator Device Location (pulsing blue dot with accuracy circle).

---

## 8. How to Flash the ESP32 Firmware

### Option A: PlatformIO (Recommended)

1. Install [PlatformIO Core](https://platformio.org/) or the PlatformIO IDE extension in VS Code.
2. Connect your ESP32 board to your computer via USB (or plug in while RivSweep GCS Desktop is open to trigger automatic chip detection and the left-hand USB flash popup).
3. Build and flash any target environment (`esp32dev`, `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`, `esp32_display_4inch`, `esp32s3_display_4inch`, `esp32_display_7inch`, `esp32s3_display_7inch`):
   ```bash
   cd esp32_firmware
   pio run -e esp32s3_display_4inch --target upload
   ```
4. Open the serial monitor at 115200 baud:
   ```bash
   pio device monitor -b 115200
   ```
5. Expected boot output:
   ```
   [ESP32] Initializing RivSweep Catamaran Controller...
   [WIFI] SoftAP 'RiverBoat_Network' active at 192.168.4.1:81
   [WEBSOCKET] Server listening on port 81
   [CRYPTO] Hardware AES-256-CBC engine initialized
   ```

### Option B: Arduino IDE

1. Install **ESP32 by Espressif Systems** via Boards Manager.
2. Install required libraries: `ArduinoJson` (v6.21.6), `TinyGPSPlus` (v1.1.0), `WebSockets` by Markus Sattler, `Adafruit MPU6050`, `Adafruit Unified Sensor`, and `LovyanGFX` (required for `4inch` / `7inch` display builds).
3. Select board: **ESP32 Dev Module**, Upload Speed: **921600**, Port: Your COM port.
4. Compile and flash.

---

## 9. How to Run the Flutter Application

### Step 1: Connect to Boat Wi-Fi
On your laptop, tablet, or Android phone (RivSweep GCS verifies the connected Wi-Fi SSID via `WifiSsidService` before initiating telemetry link):
- **SSID**: `RiverBoat_Network`
- **Password**: Auto-generated per-boat credential provisioned during USB setup (`provision_boat` `"pass"` key, hidden behind reveal toggle in **Connection Settings**). **Double-tap anywhere** on an attached 4"/7" boat touchscreen to inspect Owner Contact Details & Boat Identity.
- **Default IP**: `192.168.4.1:81` (WebSocket) • `192.168.4.1:80` (HTTP `/version` & `/ota`)

### Step 2: Launch App

```bash
cd flutter_app
flutter pub get

# On Windows Desktop:
flutter run -d windows

# On Android (Device or Tablet):
flutter run -d <device-id>

# Build Production Standalone Android APK:
flutter build apk --release
```

### Step 3: Offline UI Demo Mode (Zero Hardware Testing)

If testing without physical boat hardware:
1. Launch the RivSweep GCS app on PC, Tablet, or Phone.
2. On Desktop: Click the **1-CLICK CONNECT** (or **CONNECT**) pill on the top bar to open **Boat Wi-Fi / Connection Settings** and switch on **Offline UI Demo Mode** (the top pill swaps to an `EXIT DEMO` shortcut while simulated).
3. On Tablet / Mobile: Tap **CONNECT** / the Settings gear to open **Boat Wi-Fi / Connection Settings** and switch on **Offline UI Demo Mode**.
4. The simulator immediately generates moving GPS coordinates along the Gomti River channel (`kDefaultRiverCenter`: `26.8618, 80.9475`) or offshore from your live device GPS, streaming simulated battery discharge, turbidity, and IMU data.

---

## 10. Desktop Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **W** / **Up Arrow** | Drive Forward |
| **S** / **Down Arrow** | Drive Reverse |
| **A** / **Left Arrow** | Steer Left (Differential Pivot) |
| **D** / **Right Arrow** | Steer Right (Differential Pivot) |
| **Spacebar** | Emergency STOP (Zero PWM & Stop Conveyor) |
| **R** | Trigger Return-to-Home (RTH) |
| **M** | Cycle 4-Way Map Tile Style (True Dark $\to$ Classic $\to$ Daylight $\to$ Satellite) |

---

## 11. Verification & Quality Gates

- **Static Analysis**: `flutter analyze` passes with **0 warnings and 0 errors**.
- **Automated Test Suite (`51/51` test cases across `8` test files via `flutter test -j 1`)**:
  - `safety_compass_and_state_test.dart`: Parts A–D safety gating, `ARM` / dead-man interlock, `CompassHeadingMath` WMM2025 fusion & angle wrap, bare-board phantom sensor suppression, and offline `(0, 0)` map guard.
  - `river_router_service_test.dart`: `2.0m A*` + `1.0m Theta*` shortest-path water routing (`<= 28` WPs) on Gomti River bends and local radial `snapToSafeWater`.
  - `board_detector_and_usb_popup_test.dart` & `ota_and_release_test.dart`: `esptool v5` variant probe parsing, `PackageInfo` SemVer self-update loop guard, and `Esp32DisplayProfile` selection.
  - `responsive_layout_test.dart`, `liquid_glass_ui_audit_test.dart`, `debug_black_screen_test.dart` & `debug_user_flow_test.dart`: Zero overflow exceptions across Desktop (`1440x900`), Tablet (`1100x750` / `1024x576`), and Phone (`390x844`), dark/light glass compliance, and boot render checks.
- **Cryptographic Compatibility**: Firmware and GCS vectors match identically using AES-256-CBC with PKCS7 padding and 16-byte random IVs.

---

## 12. Dual-Bank Wireless Firmware Updates, Version Rollbacks & Setup Wizard

RivSweep features a complete end-to-end firmware lifecycle management pipeline requiring zero manual folder picking or binary file handling:

### 1. One-Time USB Initial Setup (`UsbEsp32SlidePopup`)
- **Single-Use Requirement**: USB cables are required **strictly once** to install the factory partition layout and initial firmware onto a fresh blank chip (afterward, both wired USB and wireless Wi-Fi OTA are supported).
- **Standalone `esptool.exe` (v5)**: Windows desktop app bundles `esptool.exe`, requiring zero Python installation on the operator's PC.
- **Auto-Detect COM Ports & Chip Variants (`BoardDetectorService`)**: Polls Espressif native USB (`VID_303A`) and UART bridges (`CP210x`, `CH340`, `CH9102`, `FTDI`), probes exact variant + flash size + MAC (`esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`), offers manual chip + **4" Display Board Profile** overrides (`auto`, `guition_4848s040`, `makerfabs_4inch`, `waveshare_43_rgb`, `wt32_sc01_plus`, `spi_st7796`), and flashes `rivsweep-<variant>-factory.bin` at `0x0`.

### 2. Dual-Bank Wireless Wi-Fi OTA Receiver
- **Fail-Safe Partitioning**: `min_spiffs.csv` allocates dual OTA slots (`app0` / `app1`). If Wi-Fi drops mid-upload, the ESP32 automatically rolls back to the working bank.
- **Port 80 HTTP Receiver**: Runs alongside WebSocket port 81. Endpoints:
  * `GET /version`: Returns active firmware version, chip variant, revision, flash size, display driver, and memory stats.
  * `POST /ota`: Accepts multipart binary upload of the matching `rivsweep-<variant>-ota.bin`.
- **Propeller Safety Interlock**: The firmware automatically disarms and cuts motors to `STOP` before writing flash chunks.

### 3. In-App Firmware Version Manager & Rollbacks (`FIRMWARE` Tab & USB Popup)
- **GitHub Release Integration**: Ground control station queries `https://api.github.com/repos/KhanTafazzul/RivSweep/releases` and separates app installers from `fw-v*` firmware releases.
- **Offline River Caching**: Downloaded binaries are cached locally in `ApplicationSupportDirectory/firmware_cache/<tag>/` so cached builds (`OFFLINE READY`) can be installed or rolled back in the field without internet access.
- **Hold-to-Confirm Flash & Rollback**: **`UPDATE FIRMWARE`**, **`REINSTALL`**, and **`USE OLDER CODE (ROLLBACK)`** with in-place **`RETRY FLASH`** recovery and automatic `2.2s` post-flash NVS provisioning + telemetry bind.

### 4. Continuous Deployment Pipeline (`.github/workflows/release.yml`)
- Pushing a release tag triggers GitHub Actions to build and publish:
  1. Multi-chip & display firmware (`rivsweep-<variant>-factory.bin` and `rivsweep-<variant>-ota.bin` across `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`, and `4inch`/`7inch` display builds)
  2. `RivSweep-GCS-Windows-Portable-x64.zip` & `RivSweep-GCS-Windows.exe`
  3. `RivSweep-GCS-Linux-x64.tar.gz`, `RivSweep-GCS-macOS.zip`, `RivSweep-GCS-Web.zip`
  4. `RivSweep-GCS-Android.apk`

---

## 13. License & Contributing

- **License**: This project is licensed under the **GNU General Public License v3.0 (GNU GPL v3)**. See the [LICENSE](LICENSE) file for complete terms and conditions.
- **Contributing**: Contributions are warmly welcomed! Please read our [CONTRIBUTING.md](CONTRIBUTING.md) guide before submitting issues or pull requests.
- **Project Maintainer**: Tafazzul Khan ([@KhanTafazzul](https://github.com/KhanTafazzul)) &bull; `khantafazzul740@gmail.com`

