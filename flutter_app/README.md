# RiverBoat Mission Control (Flutter GCS)

Production-grade, offline-first ground control station (GCS) and mapping suite for the **Autonomous Catamaran River-Cleaning Boat**. Engineered in Flutter with an **Apple Liquid Glass** design language (`apple-design` & `emilkowalsk`), edge-to-edge live mapping, 3-tier responsive adaptive layout, hardware AES-256-CBC cryptography, and offline mission planning.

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

### 1.1 Liquid Glass Material Specs (`LiquidGlassContainer`)

- **Optical Background Blur**: `BackdropFilter(filter: ImageFilter.blur(sigmaX: 22.0, sigmaY: 22.0))` with anti-aliased concentric corner radiuses (`24px` outer panels, `16px` inner cards, `999px` capsule pills).
- **Smoked Translucency**: `Color(0xB814181D)` (72% opacity deep smoked obsidian) in dark mode, adapting to maintain $\ge 7:1$ contrast over satellite and dark vector map tiles.
- **Specular Rim Lighting**: `1.0px` inner gradient border (`LinearGradient` from `Colors.white.withOpacity(0.24)` at top-left to `Colors.white.withOpacity(0.05)` at bottom-right).
- **Soft Ambient Elevation Shadow**: `BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 24, offset: Offset(0, 10))`.
- **Emil Kowalski Motion Craft**:
  - `LiquidGlassButton`: `140ms` spring scale-down to `0.97` on press/hover with specular rim brightening and `HapticFeedback.lightImpact()`.
  - Panel transitions: Crisp `220ms` spring physics (`Curves.easeOutCubic`).
  - Strict layout stability: Telemetry readouts utilize `FontFeature.tabularFigures()` so fluctuating numeric digits never cause jitter or layout shifts in surrounding UI.

### 1.2 Color Token Palette

| Token                  | Hex / Value              | Application                                                           |
| :--------------------- | :----------------------- | :-------------------------------------------------------------------- |
| `glassCanvasBg`        | `#0B0E12`                | Viewport backing behind map canvas                                    |
| `glassSurfacePrimary`  | `#14181D` (72% alpha)    | Floating command bars, side docks, HUD panels                         |
| `glassSurfaceElevated` | `#1E242C` (78% alpha)    | Nested cards, modal dialogs, status chips                             |
| `glassRimHighlight`    | `#FFFFFF` (24% $\to$ 5%) | 1.0px specular gradient border                                        |
| `accentRiverOlive`     | `#7CE0A3` / `#68B984`    | Connected Wi-Fi status, forward conveyor, navigation active           |
| `accentCyanNav`        | `#38BDF8`                | RTH backtrack route line, Home Base dock pin, operator ring           |
| `accentAmberWarn`      | `#FBBF24`                | 100m Safety Limit ring, virtual anchor hold, thermal throttle warning |
| `accentCoralDanger`    | `#F87171`                | Emergency STOP button, PNR danger alert, geofence breach              |
| `textPrimary`          | `#F8FAFC`                | Main headings, telemetry numeric values                               |
| `textSecondary`        | `#94A3B8`                | Subtitles, measurement units, inactive tabs                           |
| `textMuted`            | `#64748B`                | Footers, disabled states, grid labels                                 |

---

## 2. 3-Tier Responsive Shell Architecture

A clean adaptive layout built with Flutter's `LayoutBuilder` automatically shifts interface ergonomics based on screen width:

```
+-------------------------------------------------------------------------+
|                  RESPONSIVE VIEWPORT BREAKPOINTS                        |
|                                                                         |
| [1] DESKTOP (width >= 960dp)                                            |
|     100% Full-Bleed Map Canvas                                          |
|     +-- 60px Floating Top Glass Command Bar (Telemetry & Limit Pill)    |
|     +-- 390px Floating Right Glass Control Dock (Sliding Tabs)          |
|     +-- Full W/A/S/D / Space / R / M Keyboard Navigation                |
|                                                                         |
| [2] TABLET (600dp <= width < 960dp)                                     |
|     100% Full-Bleed Map Canvas                                          |
|     +-- 58px Compact Single-Row Top Bar                                 |
|     +-- 76px Left Vertical Glass Rail (Tab selection)                   |
|     +-- 340px Collapsible Right Glass Inspector (220ms spring drawer)   |
|     +-- Ergonomic Two-Handed Thumb Drive Overlay (156px Joystick)       |
|                                                                         |
| [3] MOBILE (width < 600dp)                                              |
|     100% Full-Bleed Map Canvas                                          |
|     +-- Two-Row Stacked Glass HUD (Brand/Status + Telemetry Bar)        |
|     +-- Bottom Thumb Controls (144px Floating Virtual Joystick)         |
|     +-- Draggable Liquid Glass Bottom Sheet (14%, 48%, 86% Snap Points) |
|     +-- Thumb-Friendly >= 52dp Touch Targets                            |
+-------------------------------------------------------------------------+
```

### Safety Envelope Rule

> [!IMPORTANT]
> The interactive **100m SAFETY LIMIT** toggle pill resides **exclusively on the main Home Screen top HUD** across all three form factors. Secondary tab views (Drive, Mission, Data) and inspector drawers only display non-interactive status badges to eliminate accidental disengagement during field operations.

---

## 3. Autonomous Navigation & River Backtrack Engine

### 3.1 Lawnmower Cleaning Sweep Planner

- Automatically fills any user-drawn polygon on the map with parallel zig-zag cleaning paths.
- **Swath Width**: Set to exactly `0.85m`, matching the physical front conveyor belt dimensions of the catamaran.
- **Minimal ESP32 Memory Footprint**: Dispatches waypoints sequentially (1 waypoint at a time) rather than overloading micro-controller memory with large mission arrays.

### 3.2 Dynamic Point of No Return (PNR) Safety Ring

- Continuously calculates real-time energy consumption against distance from Home Base:
  $$\text{Safe Radius} = \frac{\text{Battery}_{\text{remaining}}\% - 15\%}{\text{Discharge Rate per Meter}}$$
- Renders an amber safety perimeter on the map. If the boat drifts within 10 meters of the PNR boundary, an emergency audio-visual alert triggers and the GCS offers an automated Return-to-Home abort.

### 3.3 Two-Stage River Backtrack Synchronization

- **Problem**: In natural winding rivers, a traditional direct "straight-line" RTH causes the boat to collide with riverbanks or run aground on bends.
- **Solution (`RiverRouterService` & `AdaptiveRouteSyncManager`)**:
  - The GCS logs the outbound navigational path and uses Douglas-Peucker path simplification to extract up to 25 critical river-bend waypoints.
  - Automatically syncs the reverse path to the ESP32 via `sync_rth_route`.
  - When RTH is triggered, the boat steps backward along its exact outbound route through the river channel safely avoiding banks.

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

### Hardware AES-256-CBC Encryption

- **Key**: Pre-shared 32-byte key (`RiverBoatMasterSecretKey2025!#*`).
- **IV**: Dynamic 16-byte cryptographically secure random IV generated per frame.
- **Padding**: Standard PKCS#7 block padding.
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

## 8. Testing & Verification Suite

The repository includes responsive widget tests verifying zero-overflow rendering across all three target form factors:

```bash
cd flutter_app
flutter test test/responsive_layout_test.dart
```

### Verified Test Configurations

1. **Desktop Test (`1440x900`)**:
   - Asserts `DesktopLayout` renders.
   - Verifies 60px floating glass command bar, right glass dock, and map cluster layout.
2. **Tablet Test (`800x750`)**:
   - Asserts `TabletLayout` renders.
   - Verifies 76px left vertical nav rail, 340px collapsible drawer, and two-handed thumb overlay.
3. **Mobile Test (`390x844`)**:
   - Asserts `MobileLayout` renders.
   - Verifies 2-row glass HUD, floating joystick, and draggable bottom sheet snap points.
