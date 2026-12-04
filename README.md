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
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.22+-02569B?logo=flutter&logoColor=white" alt="Flutter"/></a>
  <a href="https://www.espressif.com/"><img src="https://img.shields.io/badge/ESP32-FreeRTOS-E7352C?logo=espressif&logoColor=white" alt="ESP32 FreeRTOS"/></a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20Android%20%7C%20Web-blueviolet.svg" alt="Platform"/>
  <img src="https://img.shields.io/badge/Security-AES--256--CBC-green.svg" alt="Security"/>
  <img src="https://img.shields.io/badge/Tests-17%2F17%20Passing-brightgreen.svg" alt="Tests"/>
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
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk">
    <img src="https://img.shields.io/badge/Download%20Android%20APK-v1.5.0%20(.apk)-30D158?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Windows-Portable-x64.zip">
    <img src="https://img.shields.io/badge/Download%20Windows-v1.5.0%20(.zip)-38BDF8?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Portable ZIP"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Linux-x64.tar.gz">
    <img src="https://img.shields.io/badge/Download%20Linux%20x64-v1.5.0%20(.tar.gz)-F59E0B?style=for-the-badge&logo=linux&logoColor=white" alt="Download Linux x64"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-macOS.zip">
    <img src="https://img.shields.io/badge/Download%20macOS-v1.5.0%20(.zip)-94A3B8?style=for-the-badge&logo=apple&logoColor=white" alt="Download macOS"/>
  </a>
  &nbsp;
  <a href="https://github.com/KhanTafazzul/RivSweep/releases/latest">
    <img src="https://img.shields.io/badge/GitHub%20Releases-All%20OS%20%26%205%20ESP32%20Chips-0F172A?style=for-the-badge&logo=github&logoColor=white" alt="All GitHub Releases"/>
  </a>
</p>

| Version | Release Highlights | Windows | Linux / macOS / Web | Android APK | ESP32 Firmware |
| :--- | :--- | :---: | :---: | :---: | :---: |
| **`v1.5.0`** <br/>*(Latest)* | • **Linux (`x64 GTK3`), macOS, Web & 5-Chip Release:** Added native Linux, macOS & Web bundles alongside Windows & Android<br/>• **Fixed Self-Update Loop:** `PackageInfo` strict SemVer comparison, ignores `fw-v*` firmware tags, requires >1 MB OS installer asset, and persists `Later` dismissal<br/>• **USB Liquid Glass Popup + Chip Selector + Rollback:** Left-hand slide-in panel (`UPDATE FIRMWARE`, `REINSTALL`, inline `USE OLDER CODE (ROLLBACK)`, in-place `RETRY FLASH`) + inline **`Chip Variant`** selector (`Auto-Detect`, `esp32s3`, `esp32`, `esp32c3`, `esp32s2`, `esp32c6`)<br/>• **Full 5-Chip ESP32 Matrix:** `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6` (`-factory.bin` & `-ota.bin`) + 4"/7" Touch Display UIs | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Windows.exe) | [Linux tar.gz](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Linux-x64.tar.gz)<br/>[macOS Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-macOS.zip)<br/>[Web Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Web.zip) | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [ESP32](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32-factory.bin) • [S3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s3-factory.bin)<br/>[C3](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32c3-factory.bin) • [S2](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32s2-factory.bin)<br/>[C6](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/rivsweep-esp32c6-factory.bin) |
| **`v1.4.2`** | • Full 5-chip ESP32 binaries + Windows packages *(CI Android APK superseded by `v1.5.0`)* | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.4.2/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.4.2/RivSweep-GCS-Windows.exe) | — | [Use v1.5.0 APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [All 5 Chips](https://github.com/KhanTafazzul/RivSweep/releases/tag/v1.4.2) |
| **`v1.3.1`** | • ESP32 USB variant detector + Windows serial bridge & Android manifest updater *(CI APK superseded by `v1.5.0`)* | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/RivSweep-GCS-Windows.exe) | — | [Use v1.5.0 APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.5.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.3.1/rivsweep-esp32-ota.bin) |
| **`v1.2.0`** | • 2.0m A* Water-Only River Routing (Theta* pruning, strict <= 28 WPs)<br/>• Apple Liquid Glass material (`0x520E131B` obsidian cool base, sigma 26 blur)<br/>• Vector Catamaran marker with conveyor chevrons & 38° radar cone | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.2.0/rivsweep-esp32-ota.bin) |
| **`v1.1.0`** | • AES-256-CBC WebSocket encryption, offline SQLite + CSV export, 100m safety envelope | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.1.0/rivsweep-esp32-ota.bin) |
| **`v1.0.0`** | • Initial autonomous catamaran & GCS release (FreeRTOS, 20kHz PWM, MPU-6050 PID) | [Portable Zip](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Windows-Portable-x64.zip)<br/>[Standalone Exe](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Windows.exe) | — | [Download APK](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/RivSweep-GCS-Android.apk) | [Factory Merged](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/rivsweep-esp32-factory.bin)<br/>[OTA Binary](https://github.com/KhanTafazzul/RivSweep/releases/download/v1.0.0/rivsweep-esp32-ota.bin) |

### ✨ What's New Since `v1.2.0` (`v1.2.0` → `v1.5.0`)
1. **New OS Targets (Linux, macOS & Web):** Added native Linux desktop (`flutter_app/linux/` → `RivSweep-GCS-Linux-x64.tar.gz`), macOS desktop (`flutter_app/macos/` → `RivSweep-GCS-macOS.zip`), and static Web (`RivSweep-GCS-Web.zip`) builds alongside Windows and Android.
2. **All 5 ESP32 Chip Families Supported:** Expanded PlatformIO + `config.h` pinouts & CI release assets from classic `esp32` to all 5 variants (`esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`), generating both `-factory.bin` (`0x0` USB flash) and `-ota.bin` (wireless OTA) plus `/version` hardware chip telemetry.
3. **Automatic ESP32 Board Variant Detection + Manual Override:** Added `BoardDetectorService` (`esptool v5` `flash-id` probing on Windows `VID_303A` + UART bridges every 2s) paired with the inline Liquid Glass **`Chip Variant`** selector (`Auto-Detect` or explicit chip lock).
4. **Left-Hand Slide-In USB Popup with Rollback & In-Place Retry:** Added `UsbEsp32SlidePopup` sliding in cleanly from the left when any ESP32 connects via USB, featuring **`UPDATE FIRMWARE`**, **`REINSTALL`**, **`USE OLDER CODE (ROLLBACK)`** (`OFFLINE READY` cache support), `try/finally` unlock safety, **`RETRY FLASH`** + **`BACK`**, and `2.2s` post-flash auto-connect.
5. **1-Click Cross-Platform Self-Updater & Infinite-Popup Loop Fix:** Added Android `REQUEST_INSTALL_PACKAGES` 1-click APK installer (`AppUpdateDialog` + `HudAppUpdatePill`), switched to `PackageInfo` strict SemVer checks, filtered out `fw-v*` tags and incomplete `<1 MB` assets, and persisted `Later` dismissals via `SharedPreferences`.
6. **4" & 7" ESP32 Onboard Touch Display Firmware & Launch Showcase:** Added LovyanGFX 4"/7" SPI touch telemetry UIs (`display_ui.h`) with triple-tap Owner About profile synced via NVS on flash, plus the 70s launch video showcase in `README.md`.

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
| **Hardware Reflexes & Failsafes** | **ESP32 Controller** (`esp32_firmware/`) | FreeRTOS dual-core execution; 20 kHz ultrasonic motor PWM; reading NEO-6M GPS, MPU-6050 6-DOF IMU, analog Turbidity, 100k/20k battery divider, LDR twilight sensor, and 10k NTC heatsink thermistor; deterministic PID heading-hold; motor trim balancing; >70°C thermal throttling; auto-headlights & hazard lights; PID jam-clearing auto-reverse; 3.0m parking anchor; 30s signal-loss loiter; and Two-Stage Offline Recovery (`BRIDGE_30S` + `RIVER_ROUTE`). |
| **Mission Brain & Visual UI** | **RivSweep GCS** (`flutter_app/`) | 100% full-bleed edge-to-edge interactive river map (`flutter_map` v8); translucent Apple Liquid Glass design system; 3-tier responsive shell (Desktop, Tablet, Phone); operator device GPS tracking; 100m safety envelope toggle; adaptive river route sync; Lawnmower Grid cleaner (0.85m spacing); Ray-Casting virtual geofence; water quality heatmap; river flow drift vectors; PNR battery ring; and local SQLite logging + 1-click CSV export. |

---

## 2. Workspace Directory Structure

```
.
├── README.md                                  # System Architecture, Protocols & Master Guide
├── design/
│   └── logos/                                 # Vector assets, audit reports & app icon masters
│       ├── concept-c-symbol.svg               # Master Concept C symbol
│       ├── logo-white-bg.svg                  # Production logo with solid white background
│       └── logo-white-bg.png                  # 512x512 high-resolution render
├── esp32_firmware/                            # ESP32 C++ Embedded Firmware
│   ├── platformio.ini                         # PlatformIO configuration & Core 3.x libraries
│   ├── include/
│   │   ├── config.h                           # Pin mappings, PWM timers, network & constants
│   │   ├── crypto.h                           # Hardware AES-256-CBC encryption engine
│   │   ├── navigation.h                       # PID heading-hold, two-stage RTH & jam logic
│   │   └── sensors.h                          # GPS, MPU-6050, Steinhart-Hart NTC & turbidity
│   ├── src/
│   │   └── main.cpp                           # Dual-core FreeRTOS tasks & WebSocket server
│   └── README.md                              # Firmware wiring diagram & flashing guide
└── flutter_app/                               # Cross-Platform Flutter GCS Application
    ├── pubspec.yaml                           # Flutter packages & registered asset bundles
    ├── analysis_options.yaml                  # Flutter linter rules
    ├── README.md                              # Flutter architecture & operation guide
    ├── assets/
    │   └── logo/                              # Multi-resolution in-app brand badges
    ├── android/                               # Android native project & launcher mipmaps
    ├── windows/                               # Windows runner, native main.cpp & app_icon.ico
    ├── web/                                   # PWA manifest, favicon & icons
    ├── test/
    │   └── responsive_layout_test.dart        # Multi-viewport (Phone/Tablet/PC) overflow tests
    └── lib/
        ├── main.dart                          # App entry point, theme & SQLite initialization
        ├── models/
        │   ├── telemetry.dart                 # Telemetry packet model & battery analytics
        │   ├── mission_waypoint.dart          # Lawnmower grid waypoint model
        │   └── flow_vector.dart               # River drift vector model
        ├── services/
        │   ├── crypto_service.dart            # AES-256-CBC encrypt/decrypt matching ESP32
        │   ├── websocket_service.dart         # WebSocket client & 2s heartbeat keep-alive
        │   ├── database_service.dart          # Desktop FFI & Android SQLite logging + CSV
        │   ├── demo_service.dart              # Offline UI Preview simulation in Dart
        │   ├── device_location_service.dart   # Laptop/Mobile operator GPS tracking
        │   └── river_router_service.dart      # Breadcrumb smoothing & curved river routing
        ├── providers/
        │   ├── boat_provider.dart             # State management, trim, drive & safety dispatch
        │   └── mission_provider.dart          # Lawnmower sweep, geofence, 100m limit & layers
        ├── widgets/
        │   ├── liquid_glass.dart              # Apple Liquid Glass container, buttons & theme
        │   ├── glass_control_dock.dart        # Modular 3-tab dock (DRIVE, MISSION, DATA)
        │   ├── joystick_pad.dart              # Virtual claymorphic joystick
        │   ├── telemetry_badges.dart          # Telemetry chips, pills & alert banners
        │   └── map_view.dart                  # 4-way map switcher, vectors, heatmap & markers
        └── screens/
            ├── home_screen.dart               # 3-tier responsive shell (>=960, 600-960, <600)
            ├── desktop_layout.dart            # Computer full-bleed map + floating glass dock
            ├── tablet_layout.dart             # Tablet full-bleed map + collapsible inspector
            └── mobile_layout.dart             # Phone full-bleed map + draggable glass sheet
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

```
32-Byte Pre-Shared Key (PSK):
RiverBoatMasterSecretKey2025!#*
```

### End-to-End Cryptographic Flow

1. **Plaintext JSON**: UTF-8 serialized command or telemetry dictionary.
2. **Cryptographic IV Generation**: Fresh 16-byte cryptographically secure random IV generated per frame (`esp_fill_random()` on ESP32, `IV.fromSecureRandom(16)` in Flutter).
3. **PKCS7 Padding**: Aligns message to 16-byte block boundaries.
4. **AES-256-CBC Encryption**: Encrypted using hardware-accelerated `mbedtls/aes.h` on ESP32 and `pointycastle/encrypt` in Flutter.
5. **Payload Assembly**: `[ 16-Byte Initialization Vector ] + [ Ciphertext ]`.
6. **Transport Encoding**: Base64 encoded and transmitted as a WebSocket text frame.

> [!NOTE]
> For bench debugging or protocol inspection, encryption can be toggled on/off on the fly from the GCS **Data > Network & Security** tab or by setting `#define DEFAULT_ENABLE_CRYPTO false` in `esp32_firmware/include/config.h`.

---

## 5. JSON WebSocket Protocol Specification

### Ground Control Station -> Boat Commands

| Command | JSON Payload | Description |
| :--- | :--- | :--- |
| **Manual Drive** | `{"cmd":"manual","left":180,"right":180}` | Direct differential PWM (`-255` to `+255`). |
| **Conveyor Control** | `{"cmd":"conveyor","state":1}` | `1` = FORWARD, `0` = STOP, `-1` = REVERSE. |
| **Mode Switch** | `{"cmd":"mode","value":"MANUAL"}` | `MANUAL`, `GOTO`, `ANCHOR`, `RTH`, `LOITER`, `STOP`. |
| **Goto Waypoint** | `{"cmd":"goto","lat":26.8598,"lng":80.9542}` | Commands boat to navigate to coordinate. |
| **Set Home Dock** | `{"cmd":"set_home","lat":26.8592,"lng":80.9535}` | Updates Return-to-Home target dock. |
| **100m Safety Limit**| `{"cmd":"set_limits","enabled":true,"max_dist_m":100.0}` | Enables/disables boundary envelope. |
| **Reverse Route Sync**| `{"cmd":"sync_rth_route","seq":14,"pts":[[26.8598,80.9542],[26.8595,80.9538],[26.8592,80.9535]]}` | Syncs computed curved river reverse route. |
| **Headlights** | `{"cmd":"headlights","mode":"AUTO"}` | `AUTO` (LDR hysteresis), `ON`, or `OFF`. |
| **Eco Mode** | `{"cmd":"eco","enabled":true}` | `true` = 0.2 Hz telemetry, `false` = 1.0 Hz. |
| **Motor Trim** | `{"cmd":"set_trim","left":1.0,"right":0.92}` | Differential motor power balance scaling. |
| **Emergency STOP** | `{"cmd":"stop"}` | Immediately cuts all motor PWM and conveyor. |

### Boat -> Ground Control Station Telemetry (1Hz / 0.2Hz Eco)

```json
{
  "lat": 26.859542,
  "lng": 80.953812,
  "speed": 0.84,
  "heading": 134.2,
  "sats": 9,
  "fix": true,
  "yaw": 133.8,
  "pitch": 1.2,
  "roll": -0.4,
  "battery_v": 11.82,
  "battery_pct": 74.0,
  "est_min": 78,
  "temp_c": 42.6,
  "throttle": false,
  "turbidity_ntu": 18.4,
  "conveyor": 1,
  "headlights": false,
  "mode": "MANUAL",
  "drifting": false,
  "jam_clearing": false,
  "dist_home": 38.4,
  "max_dist_m": 100.0,
  "limit_enabled": true,
  "limit_triggered": false,
  "rth_seq": 14,
  "rth_stage": "IDLE",
  "rth_wp_idx": 0,
  "rth_wp_total": 3,
  "uptime_ms": 142580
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

## 7. Apple Liquid Glass Visual System & 3-Tier UI

The RivSweep GCS interface is built with an edge-to-edge live map canvas (**100% viewport**) and layered floating, translucent **Apple Liquid Glass** panels:

- **Liquid Glass Surface Material**:
  - `BackdropFilter` with `sigmaX: 26.0, sigmaY: 26.0` crystal blur.
  - Deep cool obsidian base tint (`Color(0x520E131B)` — 32% cool slate-black).
  - Prismatic specular rim lighting with sky-cyan refraction gradient (`white.withOpacity(0.55)` $\to$ `Color(0x387DD3FC)` $\to$ `white.withOpacity(0.28)`).
  - Concentric corner radii: `26px` outer docks, `16px` inner cards, `999px` telemetry capsules.
  - Interactive Emil Kowalski button feedback: `140ms` spring press scale to `0.97` with haptic feedback.
  - `FontFeature.tabularFigures()` on all telemetry numbers to prevent layout jitter.

- **Vector Catamaran & Home Dock Markers**:
  - **Top-Down Hydrodynamic Catamaran**: $56\times 56$ vector twin pontoons, live animated conveyor belt chevrons (directional forward/reverse scroll), glowing status core LED, paddle housings with water wake, 38° forward radar sight-cone, and volumetric headlights.
  - **Shortest-Arc Yaw Rotation**: Continuous $((\text{target} - \text{current} + 540) \pmod{360}) - 180$ shortest-path interpolation, completely eliminating $359^\circ \to 0^\circ$ full-circle spin-around glitch.
  - **Home Dock Pad**: $34\times 34$ glass target ring with pier "H" icon rendered strictly *underneath* the boat layer.

### 3-Tier Responsive Layouts

1. **Computer / Desktop (`width >= 960dp`)**:
   - Full-bleed map with floating top command bar (`height: 60px`, radius `20px`).
   - Floating right glass control dock (`width: 390px`, radius `24px`) with Apple-style sliding segmented tabs (`DRIVE` | `MISSION` | `DATA`).
   - Keyboard driving: `W/A/S/D` or Arrow keys to drive, `Space` for Emergency STOP, `R` for RTH, and `M` to cycle map styles.
2. **Android Tablet (`600dp <= width < 960dp`)**:
   - Full-bleed map with compact scrollable top command bar (`height: 58px`).
   - Floating left vertical navigation rail (`width: 76px`).
   - Collapsible floating right inspector (`width: 340px`) with smooth `220ms` spring animation.
   - Ergonomic two-handed drive overlay (bottom-left glass joystick `156x156dp` + bottom-right thumb action pills).
3. **Android Phone (`width < 600dp`)**:
   - Full-bleed map with two sleek stacked glass capsules (Row 1: Wi-Fi, 100m Limit, RTH, STOP; Row 2: scrollable telemetry strip).
   - Bottom thumb joystick (`144x144dp`) and action buttons.
   - Draggable liquid glass bottom sheet with snap points at `14%` (collapsed), `48%` (half-map), and `86%` (full sheet) with touch targets $\ge 52\text{dp}$.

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
2. Connect the ESP32 board to your computer via USB.
3. Build and flash:
   ```bash
   cd esp32_firmware
   pio run --target upload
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
2. Install required libraries: `ArduinoJson` (v6.21.3), `TinyGPSPlus` (v1.0.3), `WebSockets` by Markus Sattler, `Adafruit MPU6050`, and `Adafruit Unified Sensor`.
3. Select board: **ESP32 Dev Module**, Upload Speed: **921600**, Port: Your COM port.
4. Compile and flash.

---

## 9. How to Run the Flutter Application

### Step 1: Connect to Boat Wi-Fi
On your laptop, tablet, or Android phone:
- **SSID**: `RiverBoat_Network`
- **Password**: `rivercleaner`
- **Default IP**: `192.168.4.1:81`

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
2. On Desktop: Click the **WIFI / CONNECT** pill on the top bar or go to the **Data** tab and switch on **Offline UI Demo Mode**.
3. On Tablet / Mobile: Open the Connection Modal and switch on **Offline UI Demo Mode**.
4. The simulator immediately generates moving GPS coordinates along the Gomti River channel (`kDefaultRiverCenter`: `26.8592, 80.9535`) or offshore from your live device GPS, streaming simulated battery discharge, turbidity, and IMU data.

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
- **Responsive Layout Verification**: Multi-viewport widget test suite (`flutter_app/test/responsive_layout_test.dart`) confirms zero overflow exceptions across Desktop (`1440x900`), Tablet (`1100x750`), and Phone (`390x844`).
- **Cryptographic Compatibility**: Firmware and GCS vectors match identically using AES-256-CBC with PKCS7 padding and 16-byte random IVs.

---

## 12. Dual-Bank Wireless Firmware Updates, Version Rollbacks & Setup Wizard

RivSweep features a complete end-to-end firmware lifecycle management pipeline requiring zero manual folder picking or binary file handling:

### 1. One-Time USB Initial Setup (`FirstRunSetupDialog`)
- **Single-Use Requirement**: USB cables are required **strictly once** to install the factory partition layout and initial firmware onto a fresh blank chip.
- **Standalone `esptool.exe`**: Windows desktop app bundles `windows/runner/tools/esptool.exe` directly, requiring zero Python installation on the operator's PC.
- **Auto-Detect COM Ports**: Detects Silicon Labs CP210x, CH340, and FTDI chips with hardware names and flashes the full-chip merged image (`rivsweep-esp32-factory.bin`) at `0x0`.

### 2. Dual-Bank Wireless Wi-Fi OTA Receiver
- **Fail-Safe Partitioning**: `min_spiffs.csv` allocates two equal ~1.9MB application slots (`app0` and `app1`). If Wi-Fi signal drops mid-upload, the ESP32 automatically rolls back to the existing working bank.
- **Port 80 HTTP Receiver**: Runs alongside the WebSocket port 81. Endpoints:
  * `GET /version`: Returns active firmware version tag and memory stats.
  * `POST /ota`: Accepts multipart binary upload of `rivsweep-esp32-ota.bin`.
- **Propeller Safety Interlock**: The firmware automatically cuts motors to `STOP` before writing flash chunks, preventing propellers from spinning unattended.

### 3. In-App Firmware Version Manager & Rollbacks
- **GitHub Release Integration**: Ground control station queries `https://api.github.com/repos/KhanTafazzul/rivsweep/releases` and displays full release history.
- **Offline River Caching**: Downloaded binaries are cached locally in `ApplicationSupportDirectory/firmware_cache/<tag>/` so previously downloaded versions can be installed or rolled back in the field without cellular connection.
- **1-Click Actions**:
  * Newer release: **`UPDATE VIA WI-FI`**
  * Older release: **`INSTALL VIA WI-FI (ROLLBACK)`** with safety confirmation dialog.
  * Current release: **`REINSTALL VIA WI-FI`**

### 4. Continuous Deployment Pipeline (`.github/workflows/release.yml`)
- Pushing any semantic version tag (`git tag v1.0.0 && git push --tags`) triggers GitHub Actions to build:
  1. `rivsweep-esp32-factory.bin` (merged full-chip binary for USB)
  2. `rivsweep-esp32-ota.bin` (application binary for wireless OTA)
  3. `RivSweep-GCS-Windows.exe` (desktop executable)
  4. `RivSweep-GCS-Android.apk` (Android package)
- All 4 assets are automatically published to GitHub Releases for direct in-app consumption.

---

## 13. License & Contributing

- **License**: This project is licensed under the **GNU General Public License v3.0 (GNU GPL v3)**. See the [LICENSE](LICENSE) file for complete terms and conditions.
- **Contributing**: Contributions are warmly welcomed! Please read our [CONTRIBUTING.md](CONTRIBUTING.md) guide before submitting issues or pull requests.
- **Project Maintainer**: Tafazzul Khan ([@KhanTafazzul](https://github.com/KhanTafazzul)) &bull; `khantafazzul740@gmail.com`

