# Contributing to RivSweep

Thank you for your interest in contributing to **RivSweep**! RivSweep is an open-source, offline-first autonomous river-cleaning catamaran surface vessel (ASV) and ground control ecosystem. Our mission is to clean floating plastic pollution, debris, and monitor water quality in rivers, canals, and lakes worldwide.

We welcome all contributions: bug fixes, algorithmic improvements, UI enhancements, hardware drivers, documentation, and field testing data.

---

## Table of Contents
1. [Code of Conduct](#code-of-conduct)
2. [How Can I Contribute?](#how-can-i-contribute)
3. [Development Environment Setup](#development-environment-setup)
   - [Ground Control Station (Flutter)](#1-ground-control-station-flutter)
   - [Catamaran Firmware (ESP32 / PlatformIO)](#2-catamaran-firmware-esp32--platformio)
4. [Architecture & Coding Discipline](#architecture--coding-discipline)
5. [Git Workflow & Commit Guidelines](#git-workflow--commit-guidelines)
6. [Submitting a Pull Request](#submitting-a-pull-request)
7. [Reporting Bugs & Security Issues](#reporting-bugs--security-issues)
8. [License](#license)

---

## Code of Conduct
We are committed to providing a welcoming, inclusive, and harassment-free environment for everyone. Please be respectful, constructive, and open to feedback in all discussions, issues, and pull requests.

---

## How Can I Contribute?
- **Bug Reports:** Report glitches, crashes, or navigation quirks with detailed steps to reproduce.
- **Algorithm Optimization:** Improve our 2.0m A* shortest-path routing, Theta* string-pulling, or `Coverage pattern` (`0.85 m`) survey algorithms.
- **Hardware Integration:** Add support for additional telemetry sensors (pH, dissolved oxygen, sonar bathymetry) or 4"/7" LovyanGFX display profiles.
- **UI/UX Polish:** Enhance our Apple Liquid Glass interface, micro-interactions, or tablet layouts.
- **Documentation:** Translate guides, add wiring schematics, or improve 3D printing documentation.

---

## Development Environment Setup

### 1. Ground Control Station (Flutter)
The RivSweep GCS is built with Flutter and supports Windows, Linux (GTK3), macOS, Android, and Web.

**Prerequisites:**
- Flutter SDK `>=3.41.0` ([Install Guide](https://docs.flutter.dev/get-started/install))
- Dart SDK `>=3.4.0`
- Visual Studio 2022 (with Desktop development with C++) for Windows desktop builds
- Linux GTK3 dev libraries (`libgtk-3-dev`, `libsqlite3-dev`, `clang`, `cmake`, `ninja-build`) for Linux builds
- Android Studio / SDK 36 for Android APK builds

**Setup & Execution:**
```bash
# Clone the repository
git clone https://github.com/KhanTafazzul/RivSweep.git
cd RivSweep/flutter_app

# Fetch dependencies
flutter pub get

# Run static analysis (must report 0 issues)
flutter analyze

# Run the comprehensive test suite
flutter test

# Launch in debug mode with local simulation
flutter run -d windows
```

### 2. Catamaran Firmware (ESP32 / PlatformIO)
The onboard firmware supports `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`, and 4"/7" LovyanGFX touchscreen targets.

**Prerequisites:**
- [PlatformIO Core](https://platformio.org/) or PlatformIO IDE extension in VS Code
- Supported ESP32 board (`ESP-WROOM-32`, `ESP32-S3`, `ESP32-C3`, `ESP32-S2`, `ESP32-C6`, or 4"/7" Touch Board)

**Setup & Build:**
```bash
cd RivSweep/esp32_firmware

# Compile specific target(s) & generate -ota.bin / merged -factory.bin assets
pio run -e esp32s3
pio run -e esp32s3_display_4inch

# Flash to connected ESP32 via USB
pio run -e esp32s3 --target upload

# Open Serial Monitor (115200 baud)
pio device monitor -b 115200
```

---

## Architecture & Coding Discipline
Please adhere to these architectural standards when submitting code:

1. **Split-Brain Architectural Division:**
   - **ESP32 Firmware** handles real-time safety, 20 kHz motor PWM, PID heading control, thermal throttling, sensor presence validation (`imu_ok`, `gps_ok`, `batt_ok`, `temp_ok`, `turb_ok`), and two-stage emergency return.
   - **Flutter GCS** handles mission planning, offline-safe map rendering, route optimization, and local SQLite telemetry/action logging.
2. **Apple Liquid Glass Design System:**
   - Build overlays, buttons, and cards exclusively with `LiquidGlassLens`, `LiquidGlassButton`, `LiquidGlassOrb`, and `LiquidGlassHoldButton` (`sigma: 6` pills/orbs, `sigma: 12` sheets, concentric `26px` / `16px` / `999px` radii).
   - Use `FontFeature.tabularFigures()` on all numeric telemetry values to prevent horizontal layout jitter.
   - Respect touch physics (scale to `0.97` on press over `140 ms`).
3. **Hardware & Routing Constraints:**
   - The ESP32 fixed-size route array accepts at most **28 waypoints** (`MAX_SYNCED_WAYPOINTS = 28` in `navigation.h`). Always run `RiverRouterService.clampForEsp32(route, maxPoints: RiverRouterService.kMaxRoutePoints)` before dispatching routes over WebSocket.
   - Never pass unfixed `(0.0, 0.0)` GPS coordinates into map centering, geofence ray-casting, or distance-to-home/PNR alarms.
4. **Safety & Privacy Interlocks:**
   - Never emit motor thrust without explicit `ARM`, keep the `500 ms` joystick dead-man timeout active, keep `E-STOP (all motors)` reachable at all times, and never log plaintext Wi-Fi credentials or unmasked phone numbers.

---

## Git Workflow & Commit Guidelines

1. **Fork the Repository:** Fork to your own GitHub account and clone locally.
2. **Create a Feature Branch:**
   ```bash
   git checkout -b feat/shortest-path-smoothing
   # or fix/battery-calculation-clamp
   # or docs/update-wiring-pinout
   ```
3. **Commit Messages (Conventional Commits):**
   - `feat: add sonar depth sensor parser in sensors.h`
   - `fix: prevent potential divide-by-zero in river router`
   - `docs: add wiring pinout table for BTS7960 motor driver`
   - `test: add unit tests for Theta* string pulling`
4. **Author Attribution:** Ensure your Git user email and name are configured properly.

---

## Submitting a Pull Request
Before opening a PR, ensure that:
- [ ] `flutter analyze` passes with **0 errors and 0 warnings**.
- [ ] `flutter test -j 1` passes all unit and widget tests (`51 / 51` cases across `8` test files).
- [ ] Affected PlatformIO firmware targets compile cleanly (`pio run -e ...`).
- [ ] New functionality includes corresponding unit or widget tests.
- [ ] The PR description clearly explains the changes and references any related issue numbers (e.g., `Closes #12`).

---

## Reporting Bugs & Security Issues
- **Public Bugs:** Submit an issue using our [GitHub Issues](https://github.com/KhanTafazzul/RivSweep/issues) tab.
- **Security Vulnerabilities:** If you discover a security vulnerability (such as an encryption or buffer overflow issue), please email `khantafazzul740@gmail.com` directly rather than creating a public issue.

---

## License
RivSweep is licensed under the **GNU General Public License v3.0 (GNU GPL v3)**. By contributing to RivSweep, you agree that your contributions will be licensed under the terms of the GNU GPL v3.
