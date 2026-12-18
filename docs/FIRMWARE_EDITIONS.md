# Firmware Editions Comparison — Standard vs. 4-Inch Touch vs. 7-Inch Touch

RivSweep firmware is built from a single codebase (`esp32_firmware/src/main.cpp`) compiled into **3 distinct hardware editions** across multiple ESP32 silicon families. Selecting the matching edition in the GCS **Firmware** tab (`Esp32HardwareTarget`) ensures the flasher downloads the exact binary with the right memory map, PSRAM flags, and display drivers.

---

## 1. Side-by-Side Comparison

| Feature / Property | **1. Standard ESP32 (Normal)** | **2. 4-Inch Touch Display** | **3. 7-Inch Touch Display** |
| :--- | :--- | :--- | :--- |
| **Build Flag (`platformio.ini`)** | *(none — headless controller)* | `-D DISPLAY_4INCH=1` | `-D DISPLAY_7INCH=1` |
| **`/version` `board` Tag** | `"esp32"` | `"esp32-4inch"` | `"esp32-7inch"` |
| **Onboard Display UI (`display_ui.h`)** | Disabled (`display_driver: "none"`) | Active (`BoatDisplayUI`, compact grid) | Active (`BoatDisplayUI`, spacious grid) |
| **Graphics Library** | None (smallest binary, zero PSRAM needed) | `lovyan03/LovyanGFX @ ^1.1.16` | `lovyan03/LovyanGFX @ ^1.1.16` |
| **Supported SoC Variants** | `esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6` | `esp32`, `esp32s3` (S3 uses `qio_opi` PSRAM & `8MB` flash) | `esp32`, `esp32s3` (S3 uses `qio_opi` PSRAM & `8MB` flash) |
| **Supported Resolutions** | — | `480×480` (Square RGB) / `800×480` (4.3" RGB) / `320×480` rotated landscape (`480×320`) | `800×480` |
| **Touch Controller Support** | — | `GT911`, `FT5x06`, `XPT2046` (Auto-probed or selectable) | `GT911` (`0x5D` I2C) |
| **Factory Release Filename** | `rivsweep-<chip>-factory.bin` | `rivsweep-<chip>-4inch-factory.bin` | `rivsweep-<chip>-7inch-factory.bin` |
| **Wireless OTA Filename** | `rivsweep-<chip>-ota.bin` | `rivsweep-<chip>-4inch-ota.bin` | `rivsweep-<chip>-7inch-ota.bin` |
| **Recommended Use Case** | Waterproof headless boat mainboard inside hull | Compact splash-proof helm deck box / handheld S3 touch unit | High-visibility onboard deck console / exhibition bench rig |

---

## 2. Detailed Differences Inside Each Edition

### A. Standard ESP32 (`Normal` / Headless Edition)
- **What runs:** Full FreeRTOS/Arduino vessel control (`sensors.h`, `navigation.h`, `crypto.h`), SoftAP (`192.168.4.1`), WebSocket (`:81`), HTTP OTA (`:80`), and `115200` baud USB Serial JSON stream.
- **What is omitted:** `BoatDisplayUI` and `LovyanGFX` are compiled out (`#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)` is false), keeping loop timing ultra-tight and freeing SPI/GPIO pins on compact SoCs (`ESP32-C3`, `ESP32-S2`, `ESP32-C6`) that lack RGB/PSRAM buses.
- **Choose this when:** Your ESP32 sits inside the sealed catamaran hull with no screen wired, or you are using an `ESP32-C3`, `ESP32-S2`, or `ESP32-C6` board.

### B. 4-Inch Touch Display (`DISPLAY_4INCH`)
Designed for compact boat deck enclosures and all-in-one ESP32-S3 LCD boards, with automatic **I2C/PSRAM board probing** paired with a manual override in GCS (**`DisplayProfileSelector`**) saved persistently in NVS (`disp_prof`):

| `DisplayProfile` Slug | Target Hardware Board | Display Bus & Panel | Touch IC & I2C Addr / Pins | Resolution |
| :--- | :--- | :--- | :--- | :--- |
| `guition_4848s040` | Guition `ESP32-4848S040` (S3 + 8MB PSRAM) | 16-bit RGB `ST7701` (`Pin BL 38`) | Capacitive `GT911` (`0x5D` or `0x14`, SDA `19`, SCL `45`) | `480×480` |
| `makerfabs_4inch` | Makerfabs 4.0" S3 Parallel RGB | 16-bit RGB `ST7701` (`Pin BL 44`) | Capacitive `GT911` (`0x5D` or `0x14`, SDA `17`, SCL `18`) | `480×480` |
| `waveshare_43_rgb` | Waveshare 4.3" S3 Touch LCD | 16-bit RGB + `CH422G` backlight | Capacitive `GT911` (`0x5D`, I2C SDA `8`, SCL `9`, `0x24`) | `800×480` |
| `wt32_sc01_plus` | Wireless-Tag `WT32-SC01 Plus` (S3) | 8-bit Parallel `ST7796` (`Pin BL 45`) | Capacitive `FT5x06` (`0x38`, SDA `6`, SCL `5`) | `320×480` |
| `spi_st7796` | Standalone 4.0" SPI Touch Module | Shared 40 MHz SPI `ST7796` | Resistive `XPT2046` (`CS 14` on ESP32-S3 / `CS 13` on Classic ESP32) | `320×480` |

- **UI Scaling (`is7 = W() >= 700`):** On 4" screens (`320–480 px` width), `BoatDisplayUI` uses tight spacing (`pad = 8 px`, header `42 px`, button height `42 px`, title `1.5x`, metric value `1.8x`). *Exception:* `waveshare_43_rgb` (`800×480`) triggers the wider layout metrics dynamically via `W() >= 700`.
- **Note on Black Screen Avoidance:** When `auto` is selected on `ESP32-S3`, `LGFX_RivSweep::configureProfile` checks `ESP.getPsramSize() > 0` and probes I2C addresses (`0x5D`/`0x14` at `19/45` -> Guition; `0x5D`/`0x14` at `17/18` -> Makerfabs; `0x24` `CH422G` at `8/9` -> Waveshare; `0x38` at `6/5` -> WT32-SC01 Plus) before falling back to `spi_st7796`. If your clone uses non-standard pullups, choose the explicit profile inside the GCS **Firmware** tab (`DisplayProfileSelector`) or USB Popup before flashing.

### C. 7-Inch Touch Display (`DISPLAY_7INCH`)
- **Hardware Driver (`ra8875_7inch`):** Dedicated SPI `Panel_RA8875` (`800×480`, 20 MHz write / 10 MHz read) + I2C capacitive `Touch_GT911` (`0x5D` on `PIN_I2C_SDA`, `PIN_I2C_SCL`).
- **UI Scaling (`is7 = true`):** Expanded margins (`pad = 14 px`, `hdrH = 56 px`, `btnH = 56 px`), large high-contrast cockpit typography (`2.4x` metric readouts, `1.8x` touch button labels, `1.8x` About screen rows), optimized for sunlit deck readability.
- **Note on Classic `esp32` + 7" RA8875 (`[env:esp32_display_7inch]`):** Supported over standard `VSPI_HOST` (`SCK 18`, `MOSI 23`, `MISO 19`, `CS 15`, `DC 5`). On `ESP32-S3` (`[env:esp32s3_display_7inch]`), uses `SPI2_HOST` (`SCK 12`, `MOSI 11`, `MISO 13`, `CS 10`, `DC 9`, `RST 46`).

---

## 3. Onboard Touchscreen Features (Shared by 4" & 7")

Both display editions render the **same 3×3 live sensor telemetry dashboard** and bottom touch bar in `display_ui.h`:

1. **Header Bar:** Boat name (`RivSweep-01`), SoftAP SSID + connected GCS client count (`AP:RiverBoat_Network (1 GCS) | LINK OK` or red `ERR: AP FAILED`), and active boat mode badge (`MANUAL`, `RTH`, `GOTO`, `ANCHOR`, `LOITER`, `STOP`).
2. **9 Real-Sensor Tiles (Never Simulated):**
   - `BATTERY` (`% + V`, or red `NO SENSOR`)
   - `GPS & HOME` (`FIX <m>`, `NO FIX`, or red `NO GPS`)
   - `SPEED / YAW` (`m/s + deg`, or amber `NO IMU`)
   - `TURBIDITY` (`NTU`, or red `NO SENSOR`)
   - `DRIVER TEMP` (`°C OK` / `THROT`, or red `NO SENSOR`)
   - `CONVEYOR / LIGHTS` (`FWD | ON`, `REV | OFF`, `STOP | OFF` — always appends headlight state)
   - `COORDINATES` (`lat, lng`, `Waiting Fix`, or red `NO GPS`)
   - `LINK / ERRORS` (`ALL SENSORS OK`, `GCS CONNECTED`, or amber `sensor_err` summary)
   - `100m SAFETY` (`ARMED 100m`, red `LIMIT HIT`, or `BYPASSED`)
3. **4 Direct Bottom Touch Actions:**
   - **`STOP`** → immediate `MODE_STOP`
   - **`RTH`** → engages Return-to-Home (`MODE_RTH`)
   - **`ANCHOR`** → toggles GPS Anchor Hold (`MODE_ANCHOR`)
   - **`CONVEYOR`** → toggles Forward Collection Belt (`1` ↔ `0`)
4. **Double-Tap Anywhere → Owner Contact & Vessel Profile Screen:**
   - Quickly double-tapping (`<= 650 ms` two taps outside the bottom buttons) switches to **`ABOUT & OWNER CONTACT`**, showing Boat Name, SoftAP SSID, Firmware Version, Owner Name, Mobile, WhatsApp, Instagram, and Email entered during GCS USB provisioning—ideal for field recovery if a boat washes ashore. Tap **`BACK TO DASHBOARD`** or double-tap again to return.

---

## 4. PlatformIO Matrix Reference (`esp32_firmware/platformio.ini`)

| PlatformIO Env | SoC Target | Edition | Flash / PSRAM |
| :--- | :--- | :--- | :--- |
| `esp32` / `esp32dev` | Classic ESP32 | Normal (Headless) | Standard `min_spiffs.csv` |
| `esp32s3` | ESP32-S3 | Normal (Headless) | Native USB CDC (`ARDUINO_USB_CDC_ON_BOOT=1`) |
| `esp32c3` | ESP32-C3 | Normal (Headless) | Native USB JTAG/Serial |
| `esp32s2` | ESP32-S2 | Normal (Headless) | Native USB CDC |
| `esp32c6` | ESP32-C6 | Normal (Headless) | `espressif32 @ 8.0.0`, Native USB |
| `esp32_display_4inch` | Classic ESP32 | 4" Touch | SPI ST7796 (`min_spiffs.csv`) |
| `esp32s3_display_4inch` | ESP32-S3 | 4" Touch (5 drivers) | `8MB` Flash + `qio_opi` PSRAM (`BOARD_HAS_PSRAM`) |
| `esp32_display_7inch` | Classic ESP32 | 7" Touch (RA8875) | `VSPI_HOST` |
| `esp32s3_display_7inch` | ESP32-S3 | 7" Touch (RA8875) | `8MB` Flash + `qio_opi` PSRAM (`BOARD_HAS_PSRAM`) |
