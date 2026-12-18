# Hardware Wiring & Chip-Safe GPIO Reference

All pin assignments below match `esp32_firmware/include/config.h` and `esp32_firmware/include/display_ui.h` verbatim. Avoid strapping, flash/PSRAM, and native USB (`D−`/`D+`) pins when custom-wiring propulsion or sensors.

---

## 1. Per-SoC Vessel Control & Sensor GPIO Matrix (`config.h`)

| Signal / Peripheral | Classic `ESP32` | `ESP32-S3` | `ESP32-C3` | `ESP32-S2` | `ESP32-C6` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Left Motor RPWM (`BTS7960`)** | `GPIO 32` | `GPIO 10` | `GPIO 2` | `GPIO 5` | `GPIO 4` |
| **Left Motor LPWM (`BTS7960`)** | `GPIO 33` | `GPIO 11` | `GPIO 5` | `GPIO 6` | `GPIO 5` |
| **Right Motor RPWM (`BTS7960`)** | `GPIO 25` | `GPIO 12` | `GPIO 10` | `GPIO 7` | `GPIO 6` |
| **Right Motor LPWM (`BTS7960`)** | `GPIO 26` | `GPIO 13` | `GPIO 20` | `GPIO 8` | `GPIO 7` |
| **Conveyor Forward (`FWD`)** | `GPIO 27` | `GPIO 14` | `GPIO 21` | `GPIO 9` | `GPIO 10` |
| **Conveyor Reverse (`REV`)** | `GPIO 14` | `GPIO 21` | `GPIO 8` | `GPIO 10` | `GPIO 11` |
| **GPS NEO-6M `RX` (`9600` baud UART1)** | `GPIO 16` | `GPIO 18` | `GPIO 9` | `GPIO 18` | `GPIO 16` |
| **GPS NEO-6M `TX`** | `GPIO 17` | `GPIO 17` | `-1` (RX only) | `GPIO 17` | `GPIO 17` |
| **IMU MPU-6050 `SDA` (`0x68` I2C)** | `GPIO 21` | `GPIO 8` | `GPIO 6` | `GPIO 33` | `GPIO 18` |
| **IMU MPU-6050 `SCL` (`400 kHz`)** | `GPIO 22` | `GPIO 9` | `GPIO 7` | `GPIO 34` | `GPIO 19` |
| **Turbidity Sensor (ADC)** | `GPIO 34` | `GPIO 4` | `GPIO 0` | `GPIO 1` | `GPIO 0` |
| **Battery Voltage Divider (ADC)** | `GPIO 35` | `GPIO 5` | `GPIO 1` | `GPIO 2` | `GPIO 1` |
| **Ambient Light LDR (ADC)** | `GPIO 36` | `GPIO 6` | `GPIO 3` | `GPIO 3` | `GPIO 2` |
| **Motor Driver NTC Thermistor (ADC)** | `GPIO 39` | `GPIO 7` | `GPIO 4` | `GPIO 4` | `GPIO 3` |
| **Auto-Headlights (White LEDs)** | `GPIO 4` | `GPIO 15` | `GPIO 8` | `GPIO 15` | `GPIO 20` |
| **Rear Brake Lights (Red LEDs)** | `GPIO 2` | `GPIO 16` | `GPIO 9` | `GPIO 16` | `GPIO 21` |

> **USB Pins Reserved on Native-USB Chips:** Keep `GPIO 19` / `20` free on `ESP32-S3`/`S2`, `GPIO 18` / `19` free on `ESP32-C3`, and `GPIO 12` / `13` free on `ESP32-C6` so hot-plug flashing and USB Serial telemetry stay reliable.

---

## 2. Motor Drivers & Analog Front-End Constants

### BTS7960 Dual H-Bridge Drivers
- **PWM Frequency:** `20,000 Hz` (`PWM_FREQ = 20000`) with `8-bit` resolution (`0–255`), preventing audible motor whine.
- **Physical Hull Spacing:** `BOAT_PONTOON_SPACING = 0.65 m`, front **Conveyor Collection Width** = `0.85 m`.
- **Enable Pins:** Tie BTS7960 `R_EN` + `L_EN` to a stable `5V` logic rail (`3.3V` compatible high-enable) and keep motor battery ground common with the ESP32 logic ground.

### Battery Divider (`3S LiPo`)
- **Resistor Network:** `100 kΩ` top resistor (from `+BATT`) + `20 kΩ` bottom resistor (to `GND`) → **`BATTERY_DIVIDER_RATIO = 6.0`**.
- **Calibration Scale:** `12.6 V` (`100%` 3S max) scales cleanly to `2.10 V` at the ESP32 ADC pin; empty cutoff `BATTERY_MIN_V = 10.5 V` (`3.5 V/cell`); Auto-RTH triggers at **`<= 15.0%`**.

### NTC Driver Temperature & Auto-Headlights
- **NTC Thermistor (`PIN_NTC_THERMISTOR`):** `10 kΩ` at `25°C` (`NTC_R0 = 10000`, `NTC_BETA = 3950`) in a voltage divider with `10 kΩ` balance resistor (`NTC_R_BALANCE = 10000`).
- **Thermal Protection:** Caps maximum PWM once driver temp reaches **`70.0°C`** (`TEMP_THROTTLE_CELSIUS`) and restores full authority when cooled to **`65.0°C`**.
- **LDR Headlights (`PIN_LDR`):** 12-bit ADC hysteresis turns lights **ON** below `1200` and **OFF** above `2000` in `AUTO` mode.

---

## 3. Touch Display Pinouts (`DISPLAY_4INCH` / `DISPLAY_7INCH`)

### Generic SPI TFT Pinout (`spi_st7796` 4" & `ra8875_7inch` 7")
- **`ESP32-S3` (`SPI2_HOST`):** `SCK = 12`, `MOSI = 11`, `MISO = 13`, `CS = 10`, `DC = 9`, `RST = 46`, `BL = 4`, `TOUCH_CS (XPT2046) = 14`.
- **Classic `ESP32` (`VSPI_HOST`):** `SCK = 18`, `MOSI = 23`, `MISO = 19`, `CS = 15`, `DC = 5`, `RST = -1`, `BL = 21`, `TOUCH_CS (XPT2046) = 13`.
- **7" RA8875 Touch:** Uses shared vessel `PIN_I2C_SDA` / `PIN_I2C_SCL` (`GT911` at `0x5D`).

> **⚠️ Shared-Pin & Display Collision Warnings (`config.h`):**
> - **`ESP32-C3` Low-Pin SoC:** `GPIO 8` is shared between `PIN_CONVEYOR_REV` and `PIN_HEADLIGHTS`, and `GPIO 9` is shared between `PIN_GPS_RX` and `PIN_BRAKELIGHTS` (do not drive all accessories simultaneously without remapping).
> - **Generic SPI Display Builds (`spi_st7796` / `ra8875_7inch`):** On `ESP32-S3`, default `SPI2_HOST` display pins (`4, 9, 10, 11, 12, 13, 14`) overlap the default `config.h` S3 propulsion/turbidity/SCL GPIOs; on Classic `ESP32`, `TFT_PIN_BL (21)` overlaps `PIN_I2C_SDA (21)`. Use integrated S3 RGB/Parallel modules below (`Guition`, `Makerfabs`, `Waveshare`, `WT32-SC01 Plus`) or remap non-conflicting GPIOs before wiring actuators alongside an external SPI display.

### Integrated 4"/4.3" S3 RGB & Parallel Display Boards (`display_ui.h`)
The 4" S3 firmware ships pre-mapped internal buses (avoid reusing LCD pins for motors/ADC sensors when running these integrated display modules):
- **Guition `ESP32-4848S040`:** `ST7701` RGB (`CS 39`, `SCK 48`, `MOSI 47`, `PCLK 21`, `BL 38`) + `GT911` (`SDA 19`, `SCL 45`).
- **Makerfabs 4.0" S3 RGB:** `ST7701` RGB (`CS 1`, `SCK 12`, `MOSI 11`, `PCLK 21`, `BL 44`) + `GT911` (`SDA 17`, `SCL 18`, `RST 38`).
- **Waveshare 4.3" S3 RGB:** `Panel_RGB` + `CH422G` (`SDA 8`, `SCL 9`, expander `0x24`, `BL 2`) + `GT911` (`INT 4`).
- **WT32-SC01 Plus:** `8-bit Parallel ST7796` (`WR 47`, `RS 0`, `D0-D7: 9,46,3,8,18,17,16,15`, `BL 45`) + `FT5x06` (`0x38`, `SDA 6`, `SCL 5`, `INT 7`).
