# RivSweep GCS Changelog

All notable safety, UX, firmware, navigation, security, and permission updates are tracked below by requirement ID.

## v1.5.5 (Apple Optical Liquid Glass Refraction, Single-Window Launch & Tablet UX Overhaul)

### What's New & Fixed Since v1.5.0
- **Real Apple Optical Liquid Glass Shader (`apple_liquid_glass.frag`, `liquid_glass_renderer`):** Replaced CSS-style `BackdropFilter` blur and fake white/light-blue border strokes with a real cross-platform GLSL optical refraction shader (`LiquidGlassLens`, `GlassBackdropHost`). Features noticeable center lens dome magnification paired with `> 3×` stronger border and corner meniscus bending + delicate chromatic dispersion clamped safely to panel half-thickness.
- **Live Map Pan, Zoom & Tile Backdrop Tracking:** Fixed static backdrop snapshots when dragging or zooming `FlutterMap` by binding `GlassBackdropRegistry.requestCapture` to `MapOptions.onMapReady`, `MapOptions.onPositionChanged`, `MapController.mapEventStream`, and trailing async tile-load settle timers.
- **Single-Window Desktop Launch & Transparent Opening Experience (`main.cpp`, `win32_window.cpp`, `splash_screen.dart`):** Eliminated the separate `460×300` loading rectangle and second dark splash route. Desktop now opens directly into a centered `1280×760` window with a lightweight transparent Apple Liquid Glass launch capsule over the live map.
- **Unified Theme Foundation & Anti-Slop Overhaul (`RivSweepTheme`, `T0.1–T0.7`):** Centralized all palette, typography (`Inter` & `JetBrains Mono` bundled offline), strict 5-color semantics, `45%` disabled style, `12 px` minimum label size, WCAG `>= 4.5:1` contrast, and High-Brightness Daylight outdoor mode.
- **Full Tablet Panel, Modal, Safety & Privacy Refinement (`H1–P3`):** Added grouped `48 dp` floating map orbs with attribution & compass, 3-step Connection Modal stepper (`Join Wi-Fi` → `Identify boat` → `Connect`) gated by SSID, masked operator contact (`Operator contact set`) & hidden Wi-Fi passphrase excluded from CSV/SQLite logs, unified Firmware Downloads & `HOLD TO FLASH` sticky bar with live-read `Installed on boat` badge gating, side-by-side Drive Compass + Disarmed/Armed controls, and plain-English readiness & mission log entries.

## v1.5.0 (Safety Gating, Compass Fusion, 4"/7" Multi-Board Touch & Field Polish)

### Part A — Safety & Control Gating
- **A1:** Gated all DRIVE controls (joystick propulsion, max speed limiter, motor trim balance & reset, conveyor modes, headlights, eco mode, anchor hold/release, set home actions, and RTH trigger) strictly on `CONNECTED` state with fresh telemetry (`< 2 s` old); disabled controls render one-line reasons (`Not connected` or `Telemetry stale`).
- **A2:** Added explicit `ARM MOTORS` / `DISARM` safety step (`BoatProvider.arm()`, `BoatProvider.disarm()`), forcing motor output to `0` until armed, persisting `ARMED`/`DISARMED` HUD status, and automatically disarming on link loss, stale telemetry (`>= 2 s`), or `60 s` idle timeout.
- **A3:** Added `500 ms` joystick dead-man timeout in `BoatProvider.runSafetyWatchdogTick()` paired with `100 ms` hold keepalives in `LiquidGlassJoystick`; zeroes motors and surfaces a live UI warning if the command stream stalls.
- **A4:** Gated the red Point-of-No-Return alert strictly to live telemetry; displays grey `Last known position, PNR not evaluated` note when offline or stale.
- **A5:** Added `LiquidGlassHoldButton` (`~1.5 s` hold-to-confirm) on `RELEASE ANCHOR`, `HOLD RTH`, and `HOLD TO FLASH`, and confirmed `CLEAR` modal prompts before clearing mission logs.
- **A6:** Renamed global header stop control to `E-STOP (all motors)` (always reachable coral button) and conveyor stop segment to `Stop conveyor`.
- **A7:** Gated `TEST RTH ROUTE` behind `isConnectedLive && !isArmed && stationary` and separated it visually under a `SIMULATION TOOL` warning card.

### Part B — Connection State Machine
- **B1:** Replaced dual/spinning link flags with a unified 5-state machine (`disconnected`, `searching`, `connecting`, `connected`, `lost`) across HUD pill, telemetry modes, and connection screen, bounded by a `6 s` connect timeout so no infinite spinner occurs.
- **B2:** Replaced placeholder `--%`, `--.-°C`, and `--` offline strings with grey `No data` labels across HUD capsules, readiness cards, and telemetry rows.
- **B3:** Greyed out the catamaran map marker when offline or stale and replaced `LAST KNOWN` with live elapsed age (`last seen X s/min ago`).
- **B4:** Added one-line readiness summary (`3 checks failing: GPS, IMU, Battery`) on Pre-Launch Readiness and blocked `START COVERAGE` launch when checks fail.
- **B5:** Added cross-platform Wi-Fi SSID detection (`WifiSsidService` + Android `MethodChannel` + Windows `netsh`) to block WebSocket connect loops until connected to Boat Wi-Fi (or wired USB/Demo), displaying timeout retry guidance.

### Part C — Firmware Center
- **C1:** Converted Firmware Center into an inline panel (`EspFirmwareCenterPanel`) embedded directly inside Dock tab 3 (`FIRMWARE`) across Desktop, Tablet, and Mobile layouts with consistent Back/Close navigation.
- **C2:** Converted hardware edition selector (`Standard ESP32`, `4-inch touch`, `7-inch touch`) to `LiquidGlassSegmentedControl` with sliding fill background and check icon (`Icons.check_circle_rounded`).
- **C3–C4:** Replaced clipped horizontal scroll chips with a 2-column Version Grid featuring distinct state badges (`Installed on boat`, `Latest available`, `Selected to flash`), and displays `Installed version: unknown, connect to read` when no device is attached.
- **C5:** Added single disabled-until-ready `HOLD TO FLASH` button with live progress bar, `CANCEL` abort control, and post-write image verification.
- **C6:** Unified offline caching into a single `Download offline` button and removed `ALL FORMATS` button clutter from the Firmware Center.
- **C7:** Added inline Markdown changelog renderer (`_FirmwareMarkdownBody`) supporting bold formatting without raw asterisks, bullets, headings, and clickable links.
- **C8:** Masked operator phone numbers everywhere (`84XXXX8491` via `BoatCryptoService.maskPhoneNumber`) and moved owner contact editing into `ConnectionPage` Settings.
- **C9:** Fixed App Update badges on Logs & Firmware panels to show `Up to date` whenever installed version >= latest remote release, only showing `UPDATE` when a newer release exists.

### Part D — Compass & Heading Fusion
- **D1–D2:** Added circular True-North Compass orb (`46x46`) above Zoom `+`, visible when rotated (or when `Always show map compass` is enabled in Overlays); tap animates back to North-Up and long-press toggles boat heading lock.
- **D3–D9:** Implemented `CompassHeadingMath` offline geomagnetic declination (`magneticDeclinationDeg`), `0.6 m/s` IMU + GPS COG blend, shortest-path `0°/360°` low-pass filter, screen-angle subtraction (`trueHeading - mapBearing`), directional heading stick arrow + `247° WSW` tip badge (`green` live, `amber` when turn rate `> 15°/s`, `grey + age` when stale), and split `Heading` / `Speed` telemetry rows.
- **D10:** Added unit tests verifying angle wrapping, declination offsets, stale-state transitions, and screen-angle conversions across multiple map bearings.

### Part E, F, G & Permissions
- **E1–E4:** Standardized `RivSweep` & `Boat Wi-Fi` terminology, `Width 0.85 m`, `Coverage pattern`, operator tooltips, `Mission log`, `Motor driver temp`, `Link encrypted`, and removed `<mbedtls/aes.h>` leaks from UI.
- **F1–F4 & Security Doc:** Masked Boat Wi-Fi password behind an explicit reveal eye toggle in `ConnectionPage` (`FirstRunSetupDialog` keeps passphrase permanently masked), added `BoatCryptoService.generateSoftApPassword()` per-boat generator, scrubbed secrets/phone numbers from SQLite action logs and console prints, and documented `AES-256-CBC` -> `AES-256-GCM` migration roadmap in [`docs/SECURITY_CIPHER_DECISION.md`](docs/SECURITY_CIPHER_DECISION.md).
- **G1–G5:** Unified active accents on Olive Green (`#30D158`), added tooltips on all floating map orbs, removed the duplicate floating moon tile-style orb from the map canvas, collapsed Mission controls into `Setup` / `Safety` / `Zones` / `Overlays`, brightened secondary dark-glass text (`#B6C3D4` / `#E2E8F0`), and increased selected outline thickness.
- **H2–H3:** Added `EXIT DEMO` header toggle when demo mode is active and timestamped SQLite operator action logging (`ARM`, `DISARM`, `E_STOP`, `RTH`, `ANCHOR`, `RELEASE_ANCHOR`, `FLASH`, `START_SWEEP`, `CLEAR_LOGS`).
- **Android Manifest Permissions:** Stripped 6 unnecessary permissions (`READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `CHANGE_WIFI_STATE`), retaining `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `ACCESS_FINE_LOCATION`/`COARSE_LOCATION`, and `REQUEST_INSTALL_PACKAGES`.

### Field Hardware Testing & UI Polish (Tablet OPD2203 & ESP32-S3 4-Inch)
- **Android Immersive Sticky Fullscreen (`MainActivity.kt`, `styles.xml`, `main.dart`):** Hid Android status and navigation bars via `SystemUiMode.immersiveSticky` and `BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE` so system icons never overlap top HUD capsules or dialogs and reveal only on swipe-down.
- **Side-by-Side `DRIVE` Compass/Arm Row & Restored Map Layer Orb:** Placed `COMPASS` and `ARM MOTORS` / `DISARM` side-by-side in `glass_control_dock.dart`, set `_alwaysShowCompass = true`, restored the circular bottom-right Map Tile Style orb in `map_view.dart` (removing duplicate `Mission -> Overlays` chips), and compacted `FIRMWARE VERSIONS` tiles to uniform `44 px` height (`NOT CONNECTED` pill + full `E-STOP (all motors)` tablet label).
- **Gomti U-Bend RTH Routing & Offline `(0,0)` Map Guard:** Extended `kDefaultGomtiRiverPolygon` / `kDefaultGomtiRiverCenterline` upstream through Pakka Pul U-bend, upgraded `snapToSafeWater` to local radial ring search, added background `detectRiverAround` lookup on `RthRouteTestPage`, prevented unfixed `(0.0, 0.0)` GPS packets from teleporting the map camera or firing false `8,900 km` PNR/geofence alarms, and rendered the offline river silhouette on the map canvas.
- **Real Sensor Presence Detection & Anti-Phantom Compass (`sensors.h`, `main.cpp`, `telemetry.dart`, `boat_provider.dart`):** Zeroed uninitialized sensor defaults, added I2C ACK checks on MPU-6050 and 8-sample ADC noise/range checks on battery, turbidity, and thermistor (`imu_ok`, `gps_ok`, `batt_ok`, `temp_ok`, `turb_ok`, `sensor_err`), and surfaced `No sensor` / `NO IMU` / `NO GPS` cleanly when hardware is disconnected.
- **Multi-Board 4" ESP32-S3 Display Auto-Detect & Double-Tap Contact Screen (`display_ui.h`, `platformio.ini`, `chip_variant_selector.dart`):** Added `[env:esp32s3_display_4inch]` and `[env:esp32s3_display_7inch]` with runtime I2C/PSRAM probing (`guition_4848s040`, `makerfabs_4inch`, `waveshare_43_rgb`, `wt32_sc01_plus`, `spi_st7796`), manual `4" Display` profile selector in GCS (`DisplayProfileSelector`), real sensor/error tiles, and **double-tap anywhere** on the touchscreen to toggle Owner Contact Details.
