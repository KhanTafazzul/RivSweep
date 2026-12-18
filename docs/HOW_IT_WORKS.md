# How Everything Works — System Architecture & Subsystems

RivSweep uses a **Split-Brain Architecture**: safety-critical motor control, PID heading regulation, sensor health checks, and signal-loss failsafes execute deterministically on the **ESP32 microcontroller** (`esp32_firmware/`), while route planning, satellite mapping, encryption, firmware management, and mission logging run on the **Flutter GCS** (`flutter_app/`).

```mermaid
flowchart LR
  subgraph GCS["Flutter GCS (Windows / Android / Linux / macOS / Web)"]
    UI["Liquid Glass UI & Map (apple_liquid_glass.frag)"]
    Safety["BoatProvider Safety FSM (DISCONNECTED to CONNECTED, ARM, 500ms Dead-Man)"]
    Router["RiverRouterService (Water-Only A* + Theta* <=28 WPs)"]
    Compass["CompassHeadingMath (WMM2025 + >=0.6 m/s GPS Blend)"]
    DB["DatabaseService SQLite + WifiSsidService + BoardDetector"]
    UI --> Safety
    UI --> Router
    Safety --> Compass
    Safety --> DB
  end

  subgraph Link["Local Communication Links"]
    WS["Wi-Fi SoftAP 192.168.4.1 / WS :81 AES-256-CBC / HTTP OTA :80"]
    USB["USB CDC or UART 115200 baud JSON + esptool v5"]
  end

  subgraph ESP["ESP32 Firmware (FreeRTOS / Arduino Core)"]
    Main["main.cpp Loop (1 Hz / 0.2 Hz Telemetry + Dual IO)"]
    Sens["sensors.h (I2C MPU-6050, UART GPS, 8-Sample ADC)"]
    Nav["navigation.h (20 kHz LEDC PWM, PID, RTH, 5s Failsafe)"]
    Disp["display_ui.h (4in / 7in LovyanGFX + Double-Tap About)"]
    Main --> Sens
    Main --> Nav
    Main --> Disp
  end

  Safety <--> WS
  DB <--> USB
  WS <--> Main
  USB <--> Main
```

---

## 1. Unified Connection State Machine (`Part B`)

All UI surfaces—top header chip, Telemetry capsules (`No data`), Pre-Launch Readiness, Drive locks, and boat map marker—read from one state machine in `BoatProvider`:

`disconnected` → `searching` → `connecting` → `connected` → `lost`

1. **Pre-Flight SSID Gate (`WifiSsidService`):** Wi-Fi connection attempts check the device's active Wi-Fi SSID first (Android `MethodChannel` / Windows `netsh wlan show interfaces`) and refuse connect loops unless joined to the configured Boat Wi-Fi (or attached via USB Serial / Demo Mode).
2. **Timeout & Stale Detection:** Connecting is bounded by a `6 s` handshake timeout (`B1`). Once connected, telemetry packets arrive every `1 s` (or `5 s` in Eco Mode); if telemetry age reaches `>= 2 s`, `BoatProvider.areDriveControlsEnabled` immediately transitions to `false`, disarming motors cleanly in the UI.
3. **Unfixed `(0, 0)` GPS Isolation:** Packets with `gps_fix == false` or near `(0.0, 0.0)` never overwrite the map viewport or trigger false `8,900 km` geofence/PNR alarms; offline boats render dimmed at the last known position or default river dock with elapsed age (`last seen X ago`).

---

## 2. Dual-Layer Motor & Link Failsafes (`Part A` + `navigation.h`)

RivSweep enforces independent hardware and software watchdogs on both sides of the link:

| Layer | Trigger | Exact Action | Source |
| :--- | :--- | :--- | :--- |
| **GCS Arm Gate** | `isArmed == false` | GCS clamps `manual` PWM to `0` (`arm` state tracked & logged on GCS) | `boat_provider.dart` |
| **GCS Idle Timeout** | Armed with no operator input for `60 s` | Auto-disarms motors (`disarm`) | `boat_provider.dart` |
| **GCS Dead-Man** | Joystick command stream stops `> 500 ms` | Zeroes Left/Right thrust + UI warning | `boat_provider.dart` |
| **ESP32 Heartbeat Loss** | No valid command packet for `5000 ms` | Enters `MODE_LOITER` (motors stopped) | `navigation.h` / `config.h` |
| **ESP32 Lost-Link RTH** | Remains in `LOITER` for `30000 ms` | Escalates to 2-stage `MODE_RTH` | `config.h` / `navigation.h` |
| **Battery Protection** | `batteryPct <= 15.0%` | Triggers Auto-RTH threshold | `config.h` |
| **Thermal Throttle** | BTS7960 NTC `>= 70.0°C` (`<= 65.0°C` restore) | Caps maximum motor PWM until cooled | `config.h` / `sensors.h` |
| **Geofence Guard** | `distHome >= 100 m` (when geofence enabled) | Sets `limit_triggered` and holds `MODE_ANCHOR` | `config.h` / `navigation.h` |

---

## 3. Water-Only A* River Router & 2-Stage Offline RTH

1. **Corridor Routing (`RiverRouterService`):**
   - Plots return or sweep paths on a `2.0 m` A\* grid restricted strictly to the water corridor polygon (including offline Gomti River fallback geometry around Pakka Pul U-bend).
   - Applies line-of-sight `Theta*` path smoothing and clamps output to **`<= 28` waypoints** (`MAX_SYNCED_WAYPOINTS = 28`) so telemetry sync fits cleanly inside ESP32 RAM and ArduinoJson frames.
   - `snapToSafeWater` searches radially around the boat/target if a point sits near a riverbank.
2. **2-Stage ESP32 Return-to-Home (`navigation.h`):**
   - **Stage 1 (`BRIDGE_30S`):** ESP32 continuously records a local `60`-point high-resolution GPS breadcrumb ring (`MAX_LOCAL_TRAIL`). On RTH activation, it backtracks out of tight coves/obstacles along recent breadcrumbs.
   - **Stage 2 (`RIVER_ROUTE`):** Smoothly transitions onto the GCS-synced reverse water corridor waypoints (`sync_rth_route` seq + `pts`) back to Home (`WAYPOINT_ARRIVE_DIST = 1.5 m`), falling back to `DIRECT` PID bearing if unsynced.

---

## 4. Real Sensor Presence Detection & Compass Heading Fusion

### Hardware Probing (`esp32_firmware/include/sensors.h`)
Bare ESP32 test boards without attached sensors must **never** emit random compass angles or fake battery percentages:
- **IMU (`imu_ok`):** Checked on boot via `Wire.begin()` I2C ACK at `0x68` (`MPU6050_I2C_ADDR`); if absent, `yaw = 0.0` and `sensor_err` emits `"No IMU"` (rendered as `NO IMU` on 4"/7" onboard tiles).
- **GPS (`gps_ok` & `gps_fix`):** Monitors UART1 incoming byte timestamps; missing module sets `gps_ok = false`, while connected-without-satellites keeps `gps_ok = true, gps_fix = false`.
- **ADC Channels (`batt_ok`, `temp_ok`, `turb_ok`):** Uses 8-sample averaged reads (`sampleAdcStats`) checking plausible voltage/thermistor divider bounds and open-pin noise spreads so floating pins report `false` instead of erratic readouts.

### Heading Fusion (`flutter_app/lib/services/compass_heading_service.dart`)
1. Computes offline **WMM2025 geomagnetic declination** for the vessel's `(lat, lng)` (`CompassHeadingMath`).
2. Uses calibrated IMU yaw when stationary or slow, and blends GPS Course-Over-Ground (`COG`) above `0.6 m/s`.
3. Smooths angles using a shortest-path low-pass filter across the `0° / 360°` boundary.
4. Subtracts live map rotation bearing (`trueHeading - mapBearing`) so the boat heading arrow and tip label (e.g. `247° WSW`) align at any map rotation, turning **Green** live, **Amber** above `15°/s` turn rate, and **Grey + age** when stale.

---

## 5. Wire Protocol & Storage

- **WebSocket Control (`:81`):** JSON frames encrypted with `AES-256-CBC` (16-byte random IV + Base64 PKCS#7, see [`SECURITY_CIPHER_DECISION.md`](SECURITY_CIPHER_DECISION.md)). Firmware-handled commands: `ping`, `manual`, `drive`, `conveyor`, `set_home`, `set_limits`, `sync_rth_route`, `goto`, `mode`, `set_trim`, `headlights`, `eco`, `set_display_profile`, `set_boat_name` / `set_name`, `set_nvs`, and `provision_boat`.
- **HTTP OTA & Version (`:80`):**
  - `GET /version`: Returns `fw_ver`, `boat_name`, `chip`, `variant`, `rev`, `flash_mb`, `board` (`esp32` / `esp32-4inch` / `esp32-7inch`), `display_profile`, `display_driver`, and `free_sketch_space`.
  - `POST /ota`: Streams binary directly to inactive OTA app partition via ESP-IDF `Update`, reboots, and relies on `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=1` with a `15 s` boot stability check (`checkOtaRollbackWatchdog`) to auto-confirm or roll back.
- **USB Serial (`115200` baud):** Emits unencrypted JSON telemetry lines (`broadcastTelemetry()`) and accepts newline JSON commands including `provision_boat` to persist `boat_name`, SoftAP `ssid`/`pass`, AES `psk`, `disp_prof`, and Owner Contact details directly into ESP32 NVS (`Preferences`).
- **Local Vault (`DatabaseService`):** Uses SQLite (`sqflite` on Android/iOS, `sqflite_common_ffi` on Windows/Linux) for operator logs, mission breadcrumbing, and CSV export with secret/phone redaction.

---

## 6. Apple Optical Liquid Glass Pipeline (`apple_liquid_glass.frag`)

To achieve uniform optical refraction across **both** Windows Skia and Android Impeller:
1. `GlassBackdropHost` wraps `FlutterMap` inside an isolated `RepaintBoundary` cleanly separated from floating HUD overlays.
2. Whenever `MapOptions.onMapReady`, `MapOptions.onPositionChanged`, `mapEventStream`, or startup/post-pan tile settle timers fire, `GlassBackdropRegistry` captures a lightweight GPU snapshot (`pixelRatio: 0.75`) and notifies attached `_RenderRefractiveGlassSurface` layers without rebuilding widget trees.
3. Each floating sheet (Top Header, `GlassControlDock`, Left Navigation Rail, `LiquidGlassSplashScreen`, dialogs, and `UsbEsp32SlidePopup`) and map orb renders via **`apple_liquid_glass.frag`** (`Squircle SDF` analytic normals), producing gentle convex center magnification (`8.5–13 px` clamped to `0.25 * minHalf`) paired with stronger perimeter/corner meniscus bending (`36–40 px` clamped to `0.48 * minHalf`), delicate chromatic dispersion, and `GlassGlow` touch ripples—with zero painted white or cyan border stripes.
