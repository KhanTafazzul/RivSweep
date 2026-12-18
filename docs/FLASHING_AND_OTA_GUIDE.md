# USB Auto-Flashing, `esptool v5` & Wireless Wi-Fi OTA Guide

RivSweep GCS eliminates external IDE tools for field firmware management through automatic USB hardware detection, a slide-in Liquid Glass popup, offline image caching, NVS credential provisioning, and wireless dual-bank OTA updates.

---

## 1. First-Time USB Wire Rule vs. Wireless Wi-Fi OTA

1. **First-Time Upload Requires USB Wire:**
   - Brand-new or erased ESP32 boards have no Wi-Fi SoftAP partition table or NVS owner/security identity yet.
   - Plugging in via USB writes the full merged **`0x0` Factory Binary** (`rivsweep-<chip><edition>-factory.bin`), which bundles:
     * Second-stage bootloader
     * Dual-OTA partition table (`min_spiffs.csv`)
     * `boot_app0`
     * Initial application firmware
   - Immediately after `hard-reset`, the GCS waits `2.2 s` for native USB re-enumeration (`ESP32-S3` / `C3` / `S2` / `C6`), opens `<COMx>` at `115200` baud, and sends `{"cmd":"provision_boat", ...}` to store `boat_name`, SoftAP `ssid`/`pass`, AES `psk`, `disp_prof`, and Owner Contact details inside NVS (`Preferences`), then joins the boat's Wi-Fi silently (on Windows via `netsh wlan`).
2. **Subsequent Updates (Wi-Fi OTA or USB Wire):**
   - Once wired-flashed at least once (or already connected wirelessly), you may flash over **USB Wire** (`0x0` factory image) OR wirelessly over **Boat Wi-Fi HTTP `/ota`** (`rivsweep-<chip><edition>-ota.bin`).
   - Whenever an ESP32 is connected via **USB Wire**, flashing locks strictly to **USB Wire Only** for deterministic recovery.

---

## 2. Automatic Board & Chip Variant Detection (`BoardDetectorService`)

Every `2 seconds` (and immediately on app launch, USB hot-plug, or opening the **FIRMWARE** tab):

1. **USB Port Scanner:** Scans Windows serial devices matching Espressif native USB (`VID_303A`) as well as `CP210x`, `CH340`, `CH9102`, and `FTDI` USB-to-UART bridges.
2. **Read-Only `esptool flash-id` Probe:** Releases any active Dart serial handle (`250 ms` settle) and runs:
   `esptool.exe --chip auto --port <COMx> --baud 115200 flash-id`
3. **Normalized Hardware Profile:** Parses chip family (`esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`), silicon revision, flash size (`4MB`, `8MB`, `16MB`), and MAC address, caching per `(COM port + MAC)`.
4. **Manual Override (`ChipVariantSelector`):** If a non-standard clone fails auto-probe, open the inline **Chip Variant** selector (`Auto-Detect`, `ESP32-S3`, `ESP32 (Classic)`, `ESP32-C3`, `ESP32-S2`, `ESP32-C6`) inside either the USB Popup or the Firmware tab to lock the target slug directly.
5. **Wireless Identification (`GET /version` & Telemetry):** When connected over Wi-Fi only, the GCS reads `"chip"`, `"variant"`, `"rev"`, `"flash_mb"`, `"board"`, and `"display_driver"` directly from the boat's telemetry and `GET /version`.

---

## 3. Left-Hand Slide-In USB Glass Popup (`UsbEsp32SlidePopup`)

Plugging an ESP32 into USB while the Desktop app is open slides a transparent Liquid Glass card in from the left (`356 px` wide):

- **Header:** Live status dot, detected board + COM badge (e.g. `ESP32-S3 • 8MB • COM5`), inline **Boat Name** input, **Hardware Edition** switch (`Standard`, `4" Touch`, `7" Touch`), and **Display Profile** picker (shown when **`4" Touch`** is chosen).
- **3 Wire Actions:**
  1. **`UPDATE FIRMWARE`:** Downloads/loads the latest release `-factory.bin` matching the detected chip + edition, flashes `0x0`, preserves boat NVS settings, and auto-connects.
  2. **`REINSTALL`:** Cleanly re-flashes from your local offline cache (`preferOfflineOnly = true`) and re-provisions fresh `Boat Name` + SoftAP + Owner credentials into NVS (if testing on a brand-new PC with an empty cache, run **`UPDATE FIRMWARE`** or **Download firmware for offline use** once first).
  3. **`USE OLDER CODE (ROLLBACK)`:** Opens an inline release list of older GitHub releases and offline-cached builds (showing **`OFFLINE READY`** / **`NO BIN`** status badges) for instant downgrade.
- **`esptool v5` Command Syntax & Recovery:**
  - Invokes `--chip <slug> --port <COMx> --baud 921600 --before default-reset --after hard-reset write-flash --flash-size detect -z 0x0 <factory.bin>`.
  - Automatically retries once at `115200` baud **only** on serial sync/timeout errors (never masking wrong-chip or missing-asset checks).
  - Always clears `isFlashing` in `finally` and displays an in-place **`RETRY FLASH`** + expandable console log so you never need to restart the app after a failed attempt.

---

## 4. Inline Firmware Tab, Offline Cache & App Self-Updater

- **Offline Caching:** Selecting any release and clicking **`Download firmware for offline use`** stores `rivsweep-<variant><edition>-factory.bin` and `-ota.bin` under `ApplicationSupportDirectory/firmware_cache/<tag>/`. Cached releases show a cloud icon (`Downloaded for offline use`) in the 2-column Version Grid.
- **Installed Firmware Verification (`F1`):** The chip icon (`Installed on boat`) only renders after an authentic live read from `GET /version` or live telemetry (`BoatProvider.hasLiveFirmwareRead`); otherwise the header clearly displays **`Installed version: Unknown — connect to read`**.
- **Dual-Bank Boot Watchdog (`checkOtaRollbackWatchdog`):** During wireless `/ota` updates, `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=1` requires the updated slot to run cleanly for **`15 seconds`** before `esp_ota_mark_app_valid_cancel_rollback()` confirms it permanently—otherwise the bootloader automatically rolls back to the previous working bank.
- **App Self-Update (`AppSelfUpdateService`):** Compares `PackageInfo.fromPlatform().version` strictly as integer SemVer tuples (`remote > installed`), ignoring `fw-v*` tags and requiring a valid platform installer (`> 1 MB` `.exe`/`.zip` on Windows or `.apk` on Android) before offering **`Update app to vX.Y.Z`**.
