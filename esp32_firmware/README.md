# ESP32 Autonomous River-Cleaning Boat Firmware

Comprehensive embedded C++ reference manual and technical implementation guide for the **Autonomous Catamaran River-Cleaning Boat**. Engineered for Espressif ESP32 with hardware AES-256-CBC encryption, deterministic GPS + IMU + PID navigation, FreeRTOS multitasking, and a multi-stage autonomous safety reflex engine.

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

The firmware utilizes the ESP32's dual Tensilica Xtensa 32-bit LX6 cores (running at 240 MHz) to strictly isolate network communications and cryptographic operations from the safety-critical real-time control loop:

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
> GPIO 34, 35, 36, and 39 are **input-only** pins on the ESP32 (ADC1). They do not feature internal pull-up or pull-down resistors, making them ideal for high-impedance analog sensor inputs.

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

### 4.4 Two-Stage Disconnect Recovery Failsafe
When the Wi-Fi WebSocket heartbeat drops for $> 5.0\text{ seconds}$, the firmware escalates through a two-stage failsafe recovery state machine:

```
                  +-----------------------------------+
                  |  Normal Flight / Manual / GOTO    |
                  +-----------------+-----------------+
                                    |
                          Heartbeat Loss > 5s
                                    |
                                    v
                  +-----------------------------------+
                  |      STAGE 1: "BRIDGE_30S"        |
                  | - Low-speed forward coast (100PWM)|
                  | - 30-second dead-reckoning window |
                  | - Emerges from under bridge/trees |
                  +--------+-----------------+--------+
                           |                 |
                   Reconnected?       Timeout (30s)?
                           |                 |
                  +--------v--------+        v
                  | Resume Mission  | +-----------------------------------+
                  +-----------------+ |      STAGE 2: "RIVER_ROUTE"       |
                                      | - Backtrack reverse breadcrumbs   |
                                      | - Follows curved river channel    |
                                      | - Reaches Home Base Dock          |
                                      +-----------------------------------+
```

1. **Stage 1 (`BRIDGE_30S`)**: Bridges and tree canopies simultaneously shield Wi-Fi signals and attenuate GPS. Instead of executing an immediate 180° turn into a bridge pillar, the boat holds course at gentle forward power for up to 30 seconds to clear the obstruction.
2. **Stage 2 (`RIVER_ROUTE`)**: If the link remains unrecovered after 30 seconds, the boat activates autonomous RTH. Rather than driving in a direct line that cuts across river bends and collides with riverbanks, the boat steps backward through the recorded GPS route breadcrumbs (`syncedRoute[25]`) to retrace its exact outbound river channel path.

---

## 5. Cryptographic Protocol & JSON Schemas

### 5.1 AES-256-CBC Transport Encryption
All WebSocket communication is protected with end-to-end symmetric encryption:
- **Pre-Shared Key**: `RiverBoatMasterSecretKey2025!#*` (32 bytes).
- **Initialization Vector**: Cryptographically secure 16-byte random IV generated per frame using `esp_fill_random()`.
- **Cipher**: AES-256-CBC with PKCS#7 padding via `<mbedtls/aes.h>`.
- **Wire Format**: `Base64( IV [16 bytes] + Ciphertext [N bytes] )`.

### 5.2 Uplink Telemetry Schema (ESP32 $\to$ Flutter, 5 Hz / 0.2 Hz Eco)
```json
{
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
  "rth_seq": 14,
  "rth_stage": "IDLE",
  "rth_wp_idx": 0,
  "rth_wp_total": 0,
  "dist_home": 34.2,
  "max_dist_m": 100.0,
  "limit_enabled": true,
  "limit_triggered": false
}
```

### 5.3 Downlink Command Schemas (Flutter $\to$ ESP32)

#### Manual Differential Drive
```json
{"cmd":"drive", "left":180, "right":180}
```
*Note: Values range from -255 to +255. Negative values engage reverse PWM.*

#### Front Conveyor Control
```json
{"cmd":"conveyor", "state":1}
```
*State values: `1` = Forward Sweep, `0` = Stop, `-1` = Reverse Eject.*

#### Synchronize Reverse River Route Breadcrumbs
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

#### Mode Selection & Safety Commands
```json
{"cmd":"mode", "value":"MANUAL"}    // Options: "MANUAL", "ANCHOR", "RTH", "STOP"
{"cmd":"goto", "lat":26.847012, "lng":80.946521}
{"cmd":"set_limit", "enabled":true} // Toggle 100m Safety Envelope
{"cmd":"set_trim", "left":1.05, "right":0.95}
{"cmd":"headlights", "mode":"AUTO"} // Options: "AUTO", "ON", "OFF"
{"cmd":"eco", "enabled":true}       // Switches telemetry from 1000ms to 5000ms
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

### Option A: PlatformIO (Recommended)
1. Connect the ESP32 board via micro-USB.
2. From the project root:
   ```bash
   cd esp32_firmware
   pio run --target upload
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
   - `ArduinoJson` (v6.21.3)
   - `TinyGPSPlus` (v1.0.3)
   - `WebSockets` by Markus Sattler (v2.4.1)
   - `Adafruit MPU6050` & `Adafruit Unified Sensor`
4. Select Board: **ESP32 Dev Module**, Flash Frequency: **80MHz**, Partition Scheme: **Default 4MB with spiffs**, Upload Speed: **921600**.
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
| **Decryption Error on WebSocket** | Key or IV mismatch | Ensure Flutter client uses the identical 32-byte key (`RiverBoatMasterSecretKey2025!#*`). |
| **Motors Stutter at Low Speed** | Static friction in propeller shafts | Increase minimum manual driving stick threshold or calibrate motor trim. |
| **Thermal Throttle Active (60% PWM)** | BTS7960 heatsink $>70^\circ\text{C}$ | Check heatsink thermal paste and verify conveyor is not jammed with debris. |
