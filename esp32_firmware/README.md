# ESP32 Autonomous River-Cleaning Boat Firmware

Comprehensive embedded C++ reference manual and technical implementation guide for the **Autonomous Catamaran River-Cleaning Boat**. Engineered across **5 Espressif chip families** (`esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`) plus **4-inch & 7-inch LovyanGFX Touch Display builds** (`esp32_display_4inch`, `esp32s3_display_4inch`, `esp32_display_7inch`, `esp32s3_display_7inch`), with hardware AES-256-CBC encryption, real sensor presence verification, explicit ARM/dead-man failsafes, deterministic GPS + IMU + PID navigation, FreeRTOS multitasking, and a multi-stage autonomous recovery engine.

---

## Table of Contents
1. [Dual-Core System Architecture](#1-dual-core-system-architecture)
2. [Physical Pinout & Hardware Interfacing](#2-physical-pinout--hardware-interfacing)
3. [Sensor Calibration & Mathematical Models](#3-sensor-calibration--mathematical-models)
4. [Autonomous Navigation & Safety Reflex Engine](#4-autonomous-navigation--safety-reflex-engine)
5. [Cryptographic Protocol & JSON Schemas](#5-cryptographic-protocol--json-schemas)
6. [LEDC Ultrasonic Motor Control](#6-ledc-ultrasonic-motor-control)
7. [Build, Flash & Calibration Runbook](#7-build-flash--calibration-runbook)
8. [Troubleshooting & Diagnostics](#8-troubleshooting--diagnostics)

---

## 1. Dual-Core System Architecture

The firmware executes on Espressif Xtensa (`esp32` / `esp32s3` / `esp32s2`) and RISC-V (`esp32c3` / `esp32c6`) SoCs using FreeRTOS to separate network/cryptographic I/O from the real-time motor control loop:

```
+-------------------------------------------------------------------------+
|                              ESP32 MCU (240 MHz)                        |
|                                                                         |
|   CORE 0: Network & Security Engine      CORE 1: Real-Time Control Loop  |
|   +--------------------------------+     +----------------------------+ |
|   | Wi-Fi 802.11 b/g/n SoftAP      |     | 50 Hz Sensor Fusion        | |
|   | (192.168.4.1 / Ch 1)           |     | - NEO-6M GPS (UART1 9600)  | |
|   |                                |     | - MPU-6050 6-DOF IMU (I2C) | |
|   | WebSocket Server (Port 81)     |     | - ADC Oversampling (12-bit)| |
|   |                                |     +-------------+--------------+ |
|   | AES-256-CBC Hardware Crypto    |                   |                |
|   | - mbedTLS Hardware Engine      |     +-------------v--------------+ |
|   | - Dynamic 16B Random IV        |     | Deterministic Navigation   | |
|   | - PKCS7 Padding & Base64       |     | - PID Heading Controller   | |
|   +---------------+----------------+     | - Two-Stage RTH Backtrack  | |
|                   |                      | - 100m Safety Limit Ring   | |
|                   | Inter-core           | - Virtual Parking Anchor   | |
|                   | Thread-Safe State    | - Prop Jam Reverse Burst   | |
|                   +=====================>+-------------+--------------+ |
|                                                        |                |
|                                          +-------------v--------------+ |
|                                          | 20 kHz Ultrasonic PWM      | |
|                                          | - Dual BTS7960 Drivers     | |
|                                          | - Front Conveyor Driver    | |
|                                          | - Navigation Lights        | |
|                                          +----------------------------+ |
+-------------------------------------------------------------------------+
```

- **Core 0 Execution**: Handles client connections, frame framing, heartbeat monitoring, and hardware accelerated AES-256-CBC decryption/encryption.
- **Core 1 Execution**: Executes a tight 50 Hz control loop. Sensor acquisition, IMU gyro integration, waypoint guidance, and differential motor output calculation run with deterministic latency unaffected by Wi-Fi traffic.

---

## 2. Physical Pinout & Hardware Interfacing

| Peripheral | Component | ESP32 GPIO | Electrical Specs | Function |
| :--- | :--- | :--- | :--- | :--- |
| **Left Motor (RPWM)** | BTS7960 H-Bridge | **GPIO 32** | 3.3V Logic $\to$ 5V Buffer | Forward PWM (20 kHz, 8-bit) |
| **Left Motor (LPWM)** | BTS7960 H-Bridge | **GPIO 33** | 3.3V Logic $\to$ 5V Buffer | Reverse PWM (20 kHz, 8-bit) |
| **Right Motor (RPWM)**| BTS7960 H-Bridge | **GPIO 25** | 3.3V Logic $\to$ 5V Buffer | Forward PWM (20 kHz, 8-bit) |
| **Right Motor (LPWM)**| BTS7960 H-Bridge | **GPIO 26** | 3.3V Logic $\to$ 5V Buffer | Reverse PWM (20 kHz, 8-bit) |
| **Conveyor FWD** | Dual MOS Driver | **GPIO 27** | 3.3V Logic Gate | Forward debris collection sweep |
| **Conveyor REV** | Dual MOS Driver | **GPIO 14** | 3.3V Logic Gate | Reverse debris ejection |
| **GPS RX (UART1)** | u-blox NEO-6M | **GPIO 16** | 3.3V TTL (Connect to GPS TX) | 9600 Baud NMEA parser |
| **GPS TX (UART1)** | u-blox NEO-6M | **GPIO 17** | 3.3V TTL (Connect to GPS RX) | Configuration channel |
| **I2C SDA** | MPU-6050 (0x68) | **GPIO 21** | 3.3V with 4.7kΩ pull-up | IMU Gyro Yaw & Accelerometer |
| **I2C SCL** | MPU-6050 (0x68) | **GPIO 22** | 3.3V with 4.7kΩ pull-up | IMU Clock Line (400 kHz) |
| **Turbidity Sensor**| Analog Optical | **GPIO 34** | Input only (ADC1_CH6) | 0.0V–3.3V mapped to 0–100 NTU |
| **Battery Divider** | 100kΩ / 20kΩ | **GPIO 35** | Input only (ADC1_CH7) | 3S LiPo Monitor (10.5V–12.6V) |
| **Light Sensor (LDR)**| Photoresistor | **GPIO 36** | Input only (ADC1_CH0) | Twilight ambient detection |
| **BTS7960 Heatsink** | 10k NTC Thermistor | **GPIO 39** | Input only (ADC1_CH3) | Steinhart-Hart thermal throttle |
| **Auto-Headlights** | White High-Flux LED | **GPIO 4** | MOSFET Gate Driver | Automatic twilight illumination |
| **Rear Brake Lights** | Red High-Flux LED | **GPIO 2** | MOSFET Gate Driver | Active braking & disconnect hazard |

> [!IMPORTANT]
> - When targeting **ESP32-S3 / C3 / S2 / C6**, `include/config.h` switches chip pinouts away from native USB (`GPIO 19/20`). Note that on S3 RGB/Parallel 4" boards (`guition_4848s040`, `makerfabs_4inch`, `waveshare_43_rgb`, `wt32_sc01_plus`) the panel runs on its native RGB/I8080 bus, while the `spi_st7796` `SPI2_HOST` fallback pins (`SCK=12, MOSI=11, MISO=13, CS=10, DC=9, RST=46, BL=4, TOUCH_CS=14`) and ESP32-C3 pins (`8, 9`) share headers defined in `include/config.h` and should not be wired simultaneously to motor/sensor channels using those GPIOs.
> - `include/sensors.h` verifies I2C ACKs on boot + periodic check (`Wire.endTransmission() == 0` for MPU-6050 — hot-plugging an IMU requires a board reboot), 8-sample ADC stability/range checks (`sampleAdcStats`) for battery/turbidity/NTC, and 5s UART byte activity for GPS so disconnected sensors report `imu_ok: false` / `gps_ok: false` / `batt_ok: false` / `temp_ok: false` / `turb_ok: false` instead of phantom values.
> - **4-Inch Multi-Board Auto-Detection (`include/display_ui.h`)**: `LGFX_RivSweep::configureProfile` auto-detects common 4" ESP32-S3 panels via I2C/PSRAM (`guition_4848s040`, `makerfabs_4inch`, `waveshare_43_rgb`, `wt32_sc01_plus`, and `spi_st7796` fallback), or accepts an explicit override via NVS (`set_display_profile`). **Double-tap anywhere** (`<650ms`) on the dashboard to open/close Owner Contact Details (SoftAP passwords stay in NVS / GCS Settings, not printed on screen).

---

## 3. Sensor Calibration & Mathematical Models

### 3.1 3S LiPo Battery Monitor (Voltage Divider)
A resistive voltage divider scales the battery voltage ($V_{batt} \le 12.6\text{ V}$) down to the safe ADC range ($V_{adc} \le 2.1\text{ V}$):
$$R_1 = 100\text{ k}\Omega,\quad R_2 = 20\text{ k}\Omega \implies \text{Ratio} = \frac{R_1 + R_2}{R_2} = \frac{100 + 20}{20} = 6.0$$
$$V_{batt} = V_{adc} \times 6.0 = \left(\frac{\text{ADC}_{\text{raw}}}{4095.0} \times 3.3\text{ V}\right) \times 6.0$$
$$\text{Percentage} = \text{clamp}\left(\frac{V_{batt} - 10.5\text{ V}}{12.6\text{ V} - 10.5\text{ V}} \times 100.0,\ 0.0,\ 100.0\right)$$
- When battery level drops to $\le 15.0\%$, the firmware forces an automatic **Return-To-Home (RTH)** escalation.

### 3.2 BTS7960 Heatsink Temperature (NTC Steinhart-Hart)
The temperature of the motor driver heatsink is monitored via a 10k NTC thermistor ($B = 3950$, $R_0 = 10000\,\Omega$ at $T_0 = 298.15\text{ K}$):
$$\frac{1}{T} = \frac{1}{T_0} + \frac{1}{B} \ln\left(\frac{R_{ntc}}{R_0}\right) \implies T_C = T - 273.15$$
- **Thermal Throttle Trigger**: If $T_C \ge 70.0^\circ\text{C}$, the firmware clamps motor PWM to a maximum of 150 (60% output) and flags `"thermal_throttle": true`.
- **Hysteresis Recovery**: Normal full power (255 PWM) is only restored once the temperature cools below $65.0^\circ\text{C}$.

### 3.3 Analog Water Turbidity Calibration
The optical turbidity sensor output voltage decreases as particulate concentration rises:
$$\text{NTU} = \text{clamp}\left((3.3\text{ V} - V_{sensor}) \times 30.3,\ 0.0,\ 100.0\right)$$

---

## 4. Autonomous Navigation & Safety Reflex Engine

### 4.1 Deterministic PID Heading-Hold
Heading error is normalized to the shortest rotational arc:
$$\Delta\theta = \text{atan2}(\sin(\theta_{\text{target}} - \theta_{\text{current}}),\ \cos(\theta_{\text{target}} - \theta_{\text{current}})) \in [-180^\circ, +180^\circ]$$
$$\text{Correction} = K_p \cdot \Delta\theta + K_i \int \Delta\theta\,dt + K_d \frac{d(\Delta\theta)}{dt}$$
*Gains*: $K_p = 1.8$, $K_i = 0.12$, $K_d = 0.45$. Anti-windup clamps the integral error accumulator to $\pm 80.0$.

### 4.2 Debris Jam Auto-Clearing Reflex
If the boat encounters floating plastic or river weeds that stall the propellers:
1. The PID heading controller reaches maximum integral saturation ($|\int \Delta\theta\,dt| \ge 75.0$).
2. The MPU-6050 angular yaw velocity drops below $2.0^\circ/\text{s}$ continuously for $\ge 2.5\text{ seconds}$.
3. **Reflex Action**: The boat disengages forward propulsion and executes a **2.0-second full reverse burst** (`jam_clearing: true`) to wash debris off the intake grille, followed by a soft re-engagement of forward navigation.

### 4.3 100m Geofence Safety Envelope
- The firmware maintains a hardcoded boundary distance limit:
  $$\text{Dist}_{\text{home}} = \text{haversine}(\text{lat}_{\text{boat}}, \text{lng}_{\text{boat}},\ \text{lat}_{\text{home}}, \text{lng}_{\text{home}}) \le 100.0\text{ m}$$
- If the boundary is breached (`limit_triggered: true`), manual driving is overridden, forward thrusters are zeroed, and Return-to-Home is auto-engaged until the boat is within safe range.

### 4.4 Disconnect Recovery Failsafe (`navigation.h`)
When the Wi-Fi WebSocket heartbeat drops for $> 5.0\text{ seconds}$ (`HEARTBEAT_TIMEOUT_MS = 5000`), the firmware enters `MODE_LOITER` hold for `30 seconds` (`LOITER_TO_RTH_MS = 30000`) and then escalates into autonomous Return-to-Home (`MODE_RTH`) through `BRIDGE_30S` (reverse breadcrumb backtracking) $\to$ `RIVER_ROUTE` (synced curved water waypoints, up to `MAX_SYNCED_WAYPOINTS = 28`) $\to$ `DIRECT` fallback:

```
                  +-----------------------------------+
                  |  Normal Flight / Manual / RTH     |
                  +-----------------+-----------------+
                                    |
                          Heartbeat Loss > 5s
                                    v
                  +-----------------------------------+
                  |   LOITER HOLD (30s Window)        |
                  +--------+-----------------+--------+
                           |                 |
                   Reconnected?       Timeout (30s)?
                           |                 v
                  +--------v--------+ +-----------------------------------+
                  | Resume Control  | | STAGE 1: "BRIDGE_30S" (Breadcrumbs)|
                  +-----------------+ | -> STAGE 2: "RIVER_ROUTE" (<=28 WP)|
                                      | -> Home Dock Arrival Hold          |
                                      +-----------------------------------+
```

1. **Stage 1 (`BRIDGE_30S`)**: Backtracks along recorded local GPS breadcrumb positions to exit tight alcoves, bridges, or shoreline obstructions.
2. **Stage 2 (`RIVER_ROUTE`)**: Once local breadcrumbs are exhausted, steps along the computed water-only route waypoints (`MAX_SYNCED_WAYPOINTS = 28` in `include/navigation.h`) to return through the river channel safely avoiding banks.

---

## 5. Cryptographic Protocol & JSON Schemas

### 5.1 AES-256-CBC Transport Encryption & Per-Boat Credentials
All WebSocket communication currently supports end-to-end symmetric encryption:
- **Credentials**: Per-boat SoftAP credentials and owner metadata are provisioned into NVS (`provision_boat`) at setup via `generateSoftApPassword()` / `include/config.h`.
- **Initialization Vector**: Cryptographically secure 16-byte random IV generated per frame using `esp_fill_random()`.
- **Cipher**: AES-256-CBC with PKCS#7 padding via `<mbedtls/aes.h>`. See [`../docs/SECURITY_CIPHER_DECISION.md`](../docs/SECURITY_CIPHER_DECISION.md) for the authenticated `AES-256-GCM` v2 migration evaluation.
- **Wire Format**: `Base64( IV [16 bytes] + Ciphertext [N bytes] )`.

### 5.2 Uplink Telemetry Schema (ESP32 $\to$ Flutter, 1 Hz / 0.2 Hz Eco) & Port 80 HTTP
Alongside WebSocket port `81`, an HTTP server on port `80` exposes `GET /version` (chip model, revision, flash MB, display driver/profile, free heap) and `POST /ota` (dual-bank `min_spiffs.csv` firmware upload with propeller disarm interlock).
```json
{
  "boat_name": "RivSweep-01",
  "lat": 26.859842,
  "lng": 80.954215,
  "gps_fix": true,
  "yaw": 142.6,
  "speed": 1.24,
  "turbidity": 18.4,
  "battery_pct": 84.5,
  "battery_v": 12.1,
  "driver_temp": 42.8,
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
  "dist_home": 34.2,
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

### 5.3 Downlink Command Schemas (Flutter $\to$ ESP32)

#### Differential Drive & Heartbeat
```json
{"cmd":"manual", "left":180, "right":180}
{"cmd":"drive", "x":0.0, "y":0.8}
{"cmd":"ping"}
```
*Note: `manual` PWM ranges from `-255` to `+255`. Explicit `ARM` + `500 ms` dead-man checks run in the Flutter GCS before emitting thrust; firmware enforces `HEARTBEAT_TIMEOUT_MS = 5000` (`5 s`) link-loss failsafe.*

#### Front Conveyor Control
```json
{"cmd":"conveyor", "state":1}
```
*State values: `1` = Forward Sweep, `0` = Stop, `-1` = Reverse Eject.*

#### Synchronize Reverse River Route Waypoints
```json
{
  "cmd": "sync_rth_route",
  "seq": 14,
  "pts": [
    [26.859842, 80.954215],
    [26.859512, 80.953840],
    [26.859100, 80.953400]
  ]
}
```

#### Mode Selection, Display Profile & Safety Commands
```json
{"cmd":"mode", "value":"MANUAL"}         // Options: "MANUAL", "ANCHOR", "RTH", "STOP"
{"cmd":"set_home", "lat":26.847012, "lng":80.946521}
{"cmd":"set_boat_name", "boat_name":"RivSweep-01"}
{"cmd":"set_limits", "enabled":true, "max_dist_m":100.0}
{"cmd":"set_trim", "left":1.05, "right":0.95}
{"cmd":"headlights", "mode":"AUTO"}      // Options: "AUTO", "ON", "OFF"
{"cmd":"eco", "enabled":true}            // Switches telemetry from 1000ms to 5000ms
{"cmd":"provision_boat", "boat_name":"RivSweep-01", "pass":"...", "display_profile":"auto"}
{"cmd":"set_nvs", "ssid":"RiverBoat_Network", "pass":"...", "aes_psk":"..."}
{"cmd":"set_display_profile", "display_profile":"guition_4848s040"}
```

---

## 6. LEDC Ultrasonic Motor Control

The boat uses 20 kHz ultrasonic PWM to eliminate audible coil whine from the brushed DC thrusters and conveyor motor:

### Arduino Core 3.x vs Core 2.x Compatibility
The firmware automatically adapts to the installed Espressif ESP32 Arduino framework version:

```cpp
#if ESP_ARDUINO_VERSION >= ESP_ARDUINO_VERSION_VAL(3, 0, 0)
    // ESP32 Arduino Core 3.x API
    ledcAttach(PIN_LEFT_RPWM, PWM_FREQ, PWM_RESOLUTION);
    ledcAttach(PIN_LEFT_LPWM, PWM_FREQ, PWM_RESOLUTION);
#else
    // Legacy ESP32 Arduino Core 2.x API
    ledcSetup(CH_LEFT_RPWM, PWM_FREQ, PWM_RESOLUTION);
    ledcAttachPin(PIN_LEFT_RPWM, CH_LEFT_RPWM);
#endif
```

---

## 7. Build, Flash & Calibration Runbook

### Option A: PlatformIO (Recommended — `esp32dev`, All 5 Chips + 4"/7" Display Builds)
1. Connect the ESP32 / ESP32-S3 / C3 / S2 / C6 board via USB.
2. From the project root:
   ```bash
   cd esp32_firmware
   # Build & flash standard ESP32, ESP32-S3, or 4-inch ESP32-S3 touch display
   # (PlatformIO's post-script scripts/build_ota_assets.py automatically writes -factory.bin & -ota.bin into release_assets/):
   pio run -e esp32s3_display_4inch --target upload
   ```
3. Open the serial monitor at 115200 baud:
   ```bash
   pio device monitor -b 115200
   ```

### Option B: Arduino IDE 2.x
1. Open Arduino IDE and add the ESP32 board package URL in **Preferences**:
   ```text
   https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json
   ```
2. Install **esp32 by Espressif Systems** (v3.0.0+ recommended) via Boards Manager.
3. Install required libraries via Library Manager:
   - `ArduinoJson` (v6.21.6)
   - `TinyGPSPlus` (v1.1.0)
   - `WebSockets` by Markus Sattler
   - `Adafruit MPU6050` & `Adafruit Unified Sensor`
   - `LovyanGFX` (for `4inch` / `7inch` display builds)
4. Select Board matching your chip (e.g., **ESP32 Dev Module** or **ESP32S3 Dev Module**), Partition Scheme: **Minimal SPIFFS (`min_spiffs.csv` dual OTA)**, Upload Speed: **921600**.
5. Compile and flash.

### Hardware Calibration Routine
1. **MPU-6050 Gyro Zero-Rate**: Keep the boat completely stationary on water for 3 seconds upon boot while `sensors.begin()` samples gyro drift offsets.
2. **Motor Trim Balance**: If the catamaran drifts slightly left or right due to propeller asymmetry, send `set_trim` with differential multipliers (e.g., `left: 1.05`, `right: 0.95`).
3. **Battery Calibration**: Measure the LiPo voltage with a digital multimeter and adjust `BATTERY_DIVIDER_RATIO` in `include/config.h` if resistors deviate from 100kΩ/20kΩ nominal values.

---

## 8. Troubleshooting & Diagnostics

| Symptom | Probable Cause | Verification & Fix |
| :--- | :--- | :--- |
| **No Wi-Fi AP Visible** | Brownout on ESP32 boot | Verify 5V buck converter supplies $\ge 2.0\text{A}$. Add a 470µF capacitor across ESP32 5V and GND. |
| **GPS Fix Stays False** | Cold start or satellite obscuration | Ensure NEO-6M antenna faces upward. In open river conditions, cold fix takes 45–90 seconds. |
| **Decryption Error on WebSocket** | Key or crypto toggle mismatch | Ensure Boat GCS and NVS share the same cipher mode / credentials (see [`../docs/SECURITY_CIPHER_DECISION.md`](../docs/SECURITY_CIPHER_DECISION.md)). |
| **Motors Stutter at Low Speed** | Static friction in propeller shafts | Increase minimum manual driving stick threshold or calibrate motor trim. |
| **Thermal Throttle Active (60% PWM)** | BTS7960 heatsink $>70^\circ\text{C}$ | Check heatsink thermal paste and verify conveyor is not jammed with debris. |
