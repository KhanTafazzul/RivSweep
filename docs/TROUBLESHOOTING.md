# Troubleshooting & Safety Recovery Guide

Quick fixes for common field hardware, flashing, display, and link issues grounded in `v1.5.5` behavior.

---

## 1. Onboard Display & Sensor Symptoms

### Screen stays black after flashing a 4" ESP32-S3 board
- **Cause:** On-board I2C/PSRAM auto-detection fell back to `spi_st7796` because the display module's touch IC is on non-standard pins, unpowered, or lacks pull-ups, OR the `Standard ESP32` (headless) edition was flashed by mistake.
- **Fix:**
  1. In GCS **FIRMWARE** tab (or USB Slide Popup), ensure **Hardware Edition** is set to **`4" Touch Display`**.
  2. Set **Display Profile** (`DisplayProfileSelector`) explicitly to your exact board (`Guition ESP32-4848S040`, `Makerfabs 4.0" S3 Parallel RGB`, `Waveshare S3 Touch LCD`, `WT32-SC01 Plus`, or `4.0" SPI ST7796S`) and save/re-flash over USB.

### `NO SENSOR`, `NO IMU`, or `NO GPS` shows on screen or GCS Readiness
- **Cause:** Starting in `v1.5.0`, the firmware verifies physical sensor presence (`imu_ok`, `gps_ok`, `batt_ok`, `temp_ok`, `turb_ok`) instead of printing dummy or floating-ADC noise values.
- **Fix:**
  - **`NO IMU`:** Verify `MPU-6050` VCC/GND and `I2C SDA/SCL` wiring cleanly (`0x68`). Because `mpu.begin()` probes at boot, reset/power-cycle the ESP32 after wiring an unplugged IMU.
  - **`NO GPS`:** Check UART `TX -> PIN_GPS_RX` / `RX -> PIN_GPS_TX` (`9600` baud). If `GPS` shows `NO FIX` (Amber) instead of `NO GPS` (Red), wiring is OK—take the boat outdoors with clear sky view for 30–60 s.
  - **`NO SENSOR` on Battery / Temp / Turbidity:** Ensure proper voltage divider (`100 kΩ / 20 kΩ`) or `10 kΩ` pull-down balance is connected cleanly; floating unconnected pins are intentionally rejected by `sampleAdcStats`.

### Double-tap Contact Screen doesn't show owner phone/name
- **Fix:** Provision the owner fields via USB flash (**Reinstall** or **Update** in the USB popup / Firmware tab) so `owner_name`, `owner_mobile`, `owner_whatsapp`, `owner_instagram`, and `owner_email` are saved in ESP32 NVS. Quickly double-tap (`<= 650 ms`) anywhere outside the 4 bottom control buttons on the 4" or 7" touchscreen to toggle it.

---

## 2. USB Flashing & `esptool v5` Errors

### `Wrong chip argument? (This chip is ESP32-S3, not ESP32)`
- **Cause:** Attempting to push a classic `esp32` build onto an `ESP32-S3` / `C3` / `S2` / `C6`, or vice versa.
- **Fix:** Let `BoardDetectorService` finish its `flash-id` probe (~0.8 s after plug-in) so the binary slug automatically switches to `esp32s3`, OR pick the right chip manually in **Chip Variant** (`ChipVariantSelector`).

### `Failed to connect to ESP32: Timed out waiting for packet header` / `COM port busy`
- **Fix:**
  1. Confirm no Serial Monitor (Arduino IDE / PlatformIO) is locking `<COMx>`.
  2. Hold the **`BOOT` (`IO0`)** button on the ESP32 board, tap **`RETRY FLASH`** inside the left-hand USB popup error banner (or re-trigger **`Hold to flash`** on the `FIRMWARE` tab), and release **`BOOT`** once `Writing at 0x0000...` begins.
  3. On native-USB `ESP32-S3` / `C3` boards, ensure you plugged into the **USB-UART / Native USB-Serial** port cleanly with a **data-capable** USB-C cable (not a charge-only cable).

### `No firmware build found for <Variant> in this release`
- **Fix:** Pick an official release tag (such as `v1.5.5` or `v1.5.0`) that includes all 5 SoC variants + `4inch` / `7inch` assets, or build locally (`pio run -e <env>`).

---

## 3. Wi-Fi Connection, Safety Gates & Telemetry Locks

### `Connect` disabled / helper (`Join Boat Wi-Fi to connect` / `Join the boat's Wi-Fi to edit`)
- **Fix:** Connect Windows or Android Wi-Fi directly to the boat's `2.4 GHz` SoftAP (`RiverBoat_Network` unless customized), tap **Rescan** in Step 1 of the **Connection** modal, then proceed to Step 3 (`Connect`).
- If traveling without hardware, toggle **Offline UI Demo Mode** in the Connection modal.

### DRIVE controls greyed out at 45% opacity or `Launch blocked`
- **Checks:**
  1. Confirm top bar pill reads **Connected** (Green) — not `Disconnected` or `Link lost`.
  2. Confirm **Arm motors** is active (`Armed` Green in DRIVE tab).
  3. If telemetry paused `>= 2 s` or joystick commands stopped for `> 500 ms` (dead-man failsafe) or idle time reached `60 s`, propulsion auto-disarms cleanly (`ARM` again once link is live).
  4. On **LOGS → Pre-Launch Readiness**, resolve all red/amber hardware checks (`GPS`, `IMU`, `Battery`, `Motor temp`) before starting an autonomous coverage sweep.

### Map jumps or stays frozen inside translucent glass panels
- **Fix:** Upgrade to **`v1.5.5`** (`flutter_app/` + updated Desktop release) which prevents unfixed `(0, 0)` GPS coordinates from moving the map and links `FlutterMap` pan/zoom/tile events directly to `GlassBackdropHost` real-time optical captures.
