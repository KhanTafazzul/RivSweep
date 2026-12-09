# RivSweep GCS (Flutter Application)

Production-grade, offline-first ground control station (GCS) and mapping suite for the **Autonomous Catamaran River-Cleaning Boat**. Engineered in Flutter with a **Water-Droplet Apple Liquid Glass** design language (`apple-design` & `emilkowalsk`), edge-to-edge live mapping with offline river fallback, 3-tier responsive adaptive layout, safety-gated marine controls, hardware AES-256-CBC cryptography, automatic ESP32 USB flashing, and offline mission planning.

---

## Table of Contents

1. [Apple Liquid Glass Visual System](#1-apple-liquid-glass-visual-system)
2. [3-Tier Responsive Shell Architecture](#2-3-tier-responsive-shell-architecture)
3. [Autonomous Navigation & River Backtrack Engine](#3-autonomous-navigation--river-backtrack-engine)
4. [Desktop Keyboard Driving & Hotkeys](#4-desktop-keyboard-driving--hotkeys)
5. [Offline Architecture & Hardware Crypto](#5-offline-architecture--hardware-crypto)
6. [Offline Telemetry Logging & CSV Export](#6-offline-telemetry-logging--csv-export)
7. [Running, Testing & Building](#7-running-testing--building)
8. [Testing & Verification Suite](#8-testing--verification-suite)

---

## 1. Apple Liquid Glass Visual System

The entire user interface is designed around an **edge-to-edge live map canvas (100% viewport)** layered with floating, translucent **Liquid Glass** surfaces:

### 1.1 Water-Droplet Liquid Glass Specs (`LiquidGlassLens`, `LiquidGlassOrb`, `LiquidGlassButton`, `LiquidGlassHoldButton`)

- **Optical Background Blur**: `BackdropFilter` with `sigma: 5.0` on floating pills/orbs (`LiquidGlassVariant.crystalOrb`) and `sigma: 15.0` on panels, sheets & dialogs (`LiquidGlassVariant.frostedSheet`), with concentric squircle radii (`26px` outer panels, `16px` inner cards, `999px` capsules).
- **Water-Droplet Translucency**: Ultra-clear tints (`glassSmokedDark: Color(0x160A131F)`, `glassCrystalOrb: Color(0x1CFFFFFF)`, `glassRecessedWell: Color(0x0BFFFFFF)`) over deep midnight backing (`#060B12`) to preserve crisp map contrast without muddy opaque boxes.
- **Prismatic Specular Rim Lighting**: Top-left 91% white catchlight $\to$ sky-cyan refraction (`#7DD3FC`) $\to$ bottom-right 65% white caustic bounce (`LiquidGlassTheme.specularRimGradient`).
- **Emil Kowalski Motion Craft & Safety Hold**:
  - `LiquidGlassButton`: `140ms` press feedback with `HapticFeedback.lightImpact()`.
  - `LiquidGlassHoldButton`: `~1.5s` hold-to-confirm progression on safety-critical actions (`RELEASE ANCHOR`, `RTH`, `FLASH`).
  - Strict layout stability: Telemetry readouts utilize `FontFeature.tabularFigures()` so fluctuating numeric digits never cause jitter or layout shifts in surrounding UI.

### 1.2 Color Token Palette (`LiquidGlassTheme` in `lib/widgets/liquid_glass.dart`)

| Token                  | Hex / Value             | Application                                                             |
| :--------------------- | :---------------------- | :---------------------------------------------------------------------- |
| `glassCanvasBg`        | `#060B12`               | Deep midnight river backing behind map canvas                           |
| `glassSurfacePrimary`  | `#0A131F` (~8.5% alpha) | Floating command bars, side docks, frosted panels                       |
| `glassSurfaceElevated` | `#FFFFFF` (16% alpha)   | Elevated cards, modal sheets, selected pills                            |
| `glassRimHighlight`    | `#FFFFFF` / `#7DD3FC`   | Prismatic top-left catchlight to bottom-right caustic rim gradient      |
| `accentRiverOlive`     | `#30D158`               | Connected status, ARMED / active state, forward conveyor, cleaned track |
| `accentCyanNav`        | `#38BDF8`               | RTH route line, Home Base dock pin, operator GPS & action accents       |
| `accentAmberWarn`      | `#FF9F0A`               | 100m Safety Limit ring, virtual anchor hold, turning heading, warnings  |
| `accentCoralDanger`    | `#FF453A`               | `E-STOP (all motors)`, PNR alert, geofence breach, missing sensor/error |
| `textPrimary`          | `#F8FAFC`               | Main headings, telemetry numeric values                                 |
| `textSecondary`        | `#E2E8F0`               | Subtitles, measurement units, inactive tabs (sunlight contrast tuned)   |
| `textMuted`            | `#B6C3D4`               | Footers, stale telemetry states, disabled explanations                  |

---

## 2. 3-Tier Responsive Shell Architecture

A clean adaptive layout built with Flutter's `LayoutBuilder` automatically shifts interface ergonomics based on screen width:

```
+-------------------------------------------------------------------------+
|                  RESPONSIVE VIEWPORT BREAKPOINTS                        |
|                                                                         |
| [1] DESKTOP (width >= 960dp)                                            |
|     100% Full-Bleed Map Canvas + Offline Gomti Channel Silhouette     |
|     +-- Floating Top Command Bar (`E-STOP (all motors)`, Link, Telemetry) |
|     +-- Floating Right Glass Dock (`DRIVE` | `MISSION` | `LOGS` | `FIRMWARE`) |
|     +-- Bottom-Right Map Stack (Compass, Zoom, Follow, Home, GPS, Style)  |
|     +-- Left Slide-In USB Flash Popup (`UsbEsp32SlidePopup`)              |
|                                                                         |
| [2] TABLET (600dp <= width < 960dp)                                     |
|     Immersive Sticky Fullscreen + Edge-to-Edge Map Canvas               |
|     +-- Compact Scrollable Top Command Bar & Pre-Launch Pill            |
|     +-- Left Vertical Glass Rail (`DRIVE` | `MISSION` | `LOGS` | `FIRMWARE`) |
|     +-- Collapsible Right Inspector + Side-by-Side Compass & `ARM` Orb  |
|     +-- Two-Handed Thumb Drive Overlay (Joystick with Dead-Man Failsafe)|
|                                                                         |
| [3] MOBILE (width < 600dp)                                              |
|     100% Full-Bleed Map Canvas                                          |
|     +-- Two-Row Stacked Glass HUD (Brand/Status + Telemetry Bar)        |
|     +-- Bottom Thumb Controls (Floating Virtual Joystick)               |
|     +-- Draggable Liquid Glass Bottom Sheet (14%, 48%, 86% Snap Points) |
|     +-- Thumb-Friendly >= 52dp Touch Targets                            |
+-------------------------------------------------------------------------+
```

### Safety Envelope & Connection State Rules

> [!IMPORTANT]
>
> - **Safety Gating**: All DRIVE controls remain disabled with explicit reasons (`Not connected`, `Telemetry stale`, `Disarmed`) until link state is `CONNECTED`, telemetry is fresh (`< 2s`), and `ARM` is explicitly engaged.
> - **Single Link State Machine**: One unified `DISCONNECTED -> SEARCHING -> CONNECTING -> CONNECTED -> LOST` state machine drives every indicator, pre-flight SSID check (`WifiSsidService`), and `"No data"` / `"No sensor"` readouts.
> - **Android Minimal Permissions**: Uses sticky immersive fullscreen (`MainActivity.kt`) with only essential network/location/Wi-Fi/install permissions cleanly scoped in `AndroidManifest.xml`.
> - The interactive **100m SAFETY LIMIT** toggle pill resides **exclusively on the main Home Screen top HUD** across all three form factors. Secondary panels only display read-only status badges.

---

## 3. Autonomous Navigation & River Backtrack Engine

### 3.1 Coverage Pattern Sweep Planner

- Automatically fills any user-drawn polygon on the map with parallel zig-zag **Coverage pattern** passes.
- **Collection Width**: Set to `0.85m`, matching the physical front conveyor belt dimensions of the catamaran (`Width 0.85 m` across Drive, Mission, and Logs).
- **Minimal ESP32 Memory Footprint**: Dispatches waypoints sequentially (1 waypoint at a time) rather than overloading microcontroller memory with large mission arrays.

### 3.2 Dynamic Point of No Return (PNR) & Offline Map Resilience

- Continuously calculates real-time energy consumption against distance from Home Base:
  $$\text{Safe Radius} = \frac{\text{Battery}_{\text{remaining}}\% - 15\%}{\text{Discharge Rate per Meter}}$$
- Only raises the PNR alarm banner when live telemetry is fresh and GPS coordinates are valid; shows `"Last known position, PNR not evaluated"` when stale, and renders `RiverRouterService.kDefaultGomtiRiverPolygon` over the grid when offline without shifting to `(0, 0)` on unfixed boards.

### 3.3 Shortest-Path River Routing & Compass Fusion

- **River Routing (`RiverRouterService`)**: Combines a `2.0m` water-only `A*` grid search with `1.0m` `Theta*` line-of-sight string-pulling (`<= 28` waypoints) and local radial `snapToSafeWater` so RTH follows curved channels cleanly without bank collisions.
- **Heading & Declination (`CompassHeadingService`)**: Low-pass shortest-arc IMU yaw blended with GPS Course-over-Ground above speed threshold, corrected via WMM2025 magnetic declination, with a `"No sensor"` guard whenever `telemetry.imuOk` is `false`.

### 3.4 Live Water Quality & Flow Vectors

- **Turbidity Heatmap**: Color-graded radial overlay (Cool Cyan $< 25\text{ NTU}$, Amber $25\text{--}60\text{ NTU}$, Coral $> 60\text{ NTU}$).
- **River Flow Vectors**: During virtual parking anchor hold, the GCS measures drift velocity and heading to compute local river current velocity and renders directional flow arrows.

---

## 4. Desktop Keyboard Driving & Hotkeys

On Desktop (Windows, macOS, Linux), full keyboard shortcuts allow driving without touching the mouse:

| Key                     | Action                   | Function                                                 |
| :---------------------- | :----------------------- | :------------------------------------------------------- |
| **W** / **Up Arrow**    | Drive Forward            | Both thrusters forward (clamped to speed limiter)        |
| **S** / **Down Arrow**  | Drive Reverse            | Both thrusters reverse                                   |
| **A** / **Left Arrow**  | Steer Left               | Differential steering (Left reverse, Right forward)      |
| **D** / **Right Arrow** | Steer Right              | Differential steering (Left forward, Right reverse)      |
| **Spacebar**            | **Emergency STOP**       | Immediate zero PWM command + front conveyor stop         |
| **R**                   | **Return to Home (RTH)** | Engages autonomous Two-Stage River Route RTH             |
| **M**                   | **Cycle Map Style**      | Cycles Dark $\to$ Satellite $\to$ Streets $\to$ Outdoors |

---

## 5. Offline Architecture & Hardware Crypto

### Direct SoftAP WebSocket

- Zero external server or cloud dependencies. The GCS communicates directly with the boat's Wi-Fi SoftAP at:
  ```text
  ws://192.168.4.1:81
  ```
- **Fallback Simulation (`DemoService`)**: Built-in simulator allows testing the entire UI, map rendering, and telemetry graphs offline on a laptop without physical hardware.

### Hardware AES-256-CBC Encryption & Credential Handling

- **Per-Boat Credentials**: SoftAP password is provisioned/generated per boat during setup (`BoatProvider` / NVS `provision_boat`) and hidden behind a reveal action; owner phone numbers are masked (`84XXXX8491`) outside settings and redacted from mission logs.
- **IV**: Dynamic 16-byte cryptographically secure random IV generated per frame.
- **Cipher**: AES-256-CBC with PKCS#7 padding (`pointycastle/encrypt`), matching ESP32 `<mbedtls/aes.h>`. See [`../docs/SECURITY_CIPHER_DECISION.md`](../docs/SECURITY_CIPHER_DECISION.md) for the authenticated `AES-256-GCM` v2 migration roadmap.
- **Format**: `Base64( IV [16 bytes] + Encrypted Payload [N bytes] )`.

---

## 6. Offline Telemetry Logging & CSV Export

- **Database Engine**: SQLite running locally via `sqflite_common_ffi` on desktop and native SQLite on Android.
- **Logged Metrics**: Timestamp, GPS Latitude/Longitude, Heading Yaw, Speed (m/s), Turbidity (NTU), Battery Voltage, Battery Percentage, Driver Temperature (°C), Operating Mode, and Jam Status.
- **1-Click CSV Export**:
  - Exports formatted file: `River_Log_YYYYMMDD_HHMM.csv`.
  - Saved directly to the user's `Documents` or `Downloads` folder.

---

## 7. Running, Testing & Building

### 7.1 Running on Desktop (Windows)

```bash
cd flutter_app
flutter pub get
flutter run -d windows
```

### 7.2 Running in Web / macOS / Linux

```bash
# macOS
flutter run -d macos

# Linux
flutter run -d linux

# Chrome (Development & UI verification)
flutter run -d chrome
```

### 7.3 Building Production Android APK

```bash
cd flutter_app
flutter pub get
flutter build apk --release
```

The compiled APK will be located at:
`flutter_app/build/app/outputs/flutter-apk/app-release.apk`

---

## 8. Testing, USB Auto-Flash & Verification Suite

Run static analysis and the full automated test suite serially:

```bash
cd flutter_app
flutter analyze
flutter test -j 1
```

### Verified Test Coverage (`51/51` tests across 6 suites)

1. **`test/safety_compass_and_state_test.dart`**: Validates `ARM`/dead-man gating, link state machine (`DISCONNECTED -> SEARCHING -> CONNECTING -> CONNECTED -> LOST`), WMM2025 compass angle wrap & screen rotation, bare-board `No sensor` suppression (`imuOk: false`), and `(0, 0)` unfixed-GPS map protection.
2. **`test/river_router_service_test.dart`**: Verifies `2.0m A*` + `1.0m Theta*` river routing (`<= 28` waypoints) and Gomti bend paths.
3. **`test/board_detector_and_usb_popup_test.dart` & `test/ota_and_release_test.dart`**: Verifies `BoardDetectorService` (`esptool v5` variant probing), `DisplayProfileSelector` (5 4-inch board profiles), and `AppSelfUpdateService` SemVer comparison (`fw-v*` exclusion).
4. **`test/responsive_layout_test.dart` & `test/liquid_glass_ui_audit_test.dart`**: Asserts zero overflow across Desktop (`1440x900`), Tablet (`1100x750`), and Mobile (`390x844`) viewports and audits Liquid Glass widget usage.
