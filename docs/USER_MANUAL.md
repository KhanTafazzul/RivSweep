# RivSweep GCS — Operator User Manual

This manual walks field operators through connecting, monitoring, driving, programming autonomous missions, and updating **RivSweep** across Windows Desktop, Android Tablet (landscape), and Mobile.

---

## 1. First Launch & Interface Overview

### Launching on Windows Desktop & Android
- **Windows Desktop:** Launches directly into a single centered `1280×760` window displaying the live river map immediately behind a compact, transparent Liquid Glass startup capsule while SQLite local storage and routing initialize (~1.2 s).
- **Android Tablet / Phone:** Runs in edge-to-edge **sticky immersive fullscreen** (`SystemUiMode.immersiveSticky`) so system navigation and status icons stay hidden and never overlap top telemetry pills. Swipe down from the top edge whenever you need OS controls.

### Display & Brightness Modes
- **Normal Dark Glass:** Ultra-transparent optical glass panels (`panelSurface: 0x10070D16`) with live map refraction and subtle text shadows for twilight or shaded operation.
- **Outdoor High-Brightness Mode:** Toggle inside **Map Settings** (tune gear orb at bottom-right of the map) to switch all panels, cards, sliders, and maps to high-contrast daylight surfaces for direct sunlight readability.

---

## 2. Global Top Header & Map Controls

The top floating bar remains visible during normal and active operations:

| Element | Behavior |
| :--- | :--- |
| **RivSweep GCS + Boat Chip (`RivSweep-01`)** | Tap the boat pill to open **Rename Boat** (`1–24` characters, no leading/trailing spaces). Changes apply after connecting. |
| **Connection Pill** | Single unified link state indicator: `Disconnected` (Grey), `Searching` (Amber), `Connecting` (Blue), `Connected` (Green), `Link lost` (Red), or `Demo mode` (Blue). Tap to connect once your device joins Boat Wi-Fi, or tap Settings gear next to it. |
| **Arm Status Pill** | Shows `Disarmed` (Neutral Grey) or `Armed` (Green). |
| **Telemetry Capsules** | `Battery`, `Temp` (motor driver °C), `Turbidity` (NTU), and `GPS`. Displays `—` and `No data` in grey whenever offline or hardware sensors report missing (`—%` for battery). |
| **Geofence Pill (`Geofence 100 m`)** | Shows whether the safety radius guard is enabled (Green) or off (Grey). |
| **Return Home** | Hold to initiate autonomous Return-to-Home along the synced river corridor. Long-press when disabled to view the lock reason. |
| **E-STOP (all motors)** | Always-visible red top-right control. Immediately zeroes all propulsion and conveyor motors and pauses active sweep automation. |

### Map Control Stack (Bottom-Right 3 Clusters)
1. **Top Group:**
   - **Compass (`North-Up` / `Heading Lock`):** Rotates dynamically with map bearing. Tap for smooth north-up reset; long-press to lock map orientation to the boat's live heading.
   - **Recentre on Boat:** Moves map camera to the vessel (green when follow-lock is active).
2. **Middle Group:** **Zoom In (`+`)** and **Zoom Out (`−`)**.
3. **Bottom Group:**
   - **Layers:** Cycles map tile styles (`Dark`, `Muted`, `Daylight`, `Satellite`).
   - **Center Home Dock:** Pans the map to the configured Home coordinate.
   - **Operator GPS:** Centers on the tablet/PC location (if GPS is locked).
   - **Map Settings:** Toggles **Always show map compass**, **Outdoor high-brightness mode**, and direct tile style selection.

---

## 3. Connecting to a Boat (3-Step Stepper & Privacy)

Tap the **Gear** icon in the top bar (or tap the **Connected** / **Demo mode** status pill; tapping **Disconnected** runs 1-click connect) to open the **Connection & Settings** modal:

1. **Step 1 — Join Wi-Fi & SoftAP Credentials:** Connect your phone, tablet, or PC to the boat's `2.4 GHz` Wi-Fi (`RiverBoat_Network` by default; 5 GHz Android devices join 2.4 GHz SoftAPs normally). Review or reveal the **SoftAP Password** (`Reveal` / `Copy` / **Generate** per-boat passphrase) here. IP and Port inputs stay locked (`Join the boat's Wi-Fi to edit`) until the app detects the boat SSID—use **Rescan** after switching Wi-Fi.
2. **Step 2 — Identify Boat:** Set **Boat name**, **Boat IP address**, **Port**, and inspect **Link encrypted** (`Advanced` long-press/toggle for cipher details). Manage **Operator Contact Details** in the **Operator Contact** card directly below Step 2 (shown cleanly as `Operator contact set` without exposing digits).
3. **Step 3 — Connect:** Establishes the encrypted WebSocket (`192.168.4.1:81`) control & telemetry link within a bounded timeout (HTTP `:80` is queried separately when checking `/version` or pushing `/ota`), or enable **Offline UI Demo Mode** from this sheet when training without hardware.

> **USB Serial Alternative (Windows Desktop):** When a boat is plugged in over USB, RivSweep GCS binds live telemetry directly over serial (`115200` baud) even without joining Wi-Fi first.

---

## 4. Right Control Dock (4 Tabs)

### Tab 1: `DRIVE` (Manual & Station Keeping)
All propulsion, conveyor, and station controls stay disabled (`45%` opacity with reason subtitle `"Not connected"` or `"Telemetry stale"`) unless live telemetry is `< 2 s` old:

1. **Compass Card + Arm Switch (Top Row):**
   - Left card displays live true heading (degrees + cardinal, e.g. `247° WSW`) or `Compass offline` with `—` when disconnected.
   - Right card toggles **`Arm motors`** ↔ **`Disarm`**. Propulsion output stays strictly `0` while `Disarmed`.
   - **Automatic Disarm:** Any link drop, telemetry age `>= 2 s`, `E-STOP`, or **`60 s`** of operator inactivity automatically disarms the vessel.
2. **Propulsion & Steering Joystick:**
   - Differential twin-hull vector pad showing Left (`L`) & Right (`R`) PWM readouts (`—` when offline).
   - **Dead-Man Failsafe (`500 ms`):** Holding or dragging transmits `100 ms` keepalives; if commands stop or focus is lost for `> 500 ms`, motors immediately return to `0` with a safety warning.
   - Adjust **Max Speed Limiter** and **Motor Trim** (L/R balance + `Reset`).
   - On Windows Desktop, keyboard shortcuts `W/A/S/D` or Arrow keys drive manually, `Space` triggers **E-STOP**, `R` triggers **RTH**, and `M` cycles map layers.
3. **Conveyor (`Width 0.85 m`):** Select `Reverse`, `Stop conveyor` (neutral unless actively running), or `Forward`. Auto-clears debris jams via timed brief reversal bursts.
4. **Headlights & Eco Mode:** Choose `Auto` (ambient LDR controlled), `On`, or `Off` (shows `Unknown` / unselected when disconnected). `Eco Mode` drops telemetry broadcast frequency from `1 Hz` to `0.2 Hz`.
5. **Station Keeping:**
   - **Anchor:** **Hold for 1.5 seconds** in the `DRIVE` tab to engage GPS drift hold (`3.0 m` tether) or `Release anchor` (on compact quick-deck orbs, engaging `Anchor` is a tap while `Release anchor` keeps the `1.5 s` safety hold).
   - **Set Home:** Pick source (`Boat position` or `Device GPS`), then **Hold for 1.5 seconds** to overwrite Home dock coordinates.

### Tab 2: `MISSION` (Autonomous Coverage & Safety Zones)
Organized into four collapsible sections (`Setup`, `Safety`, `Zones`, `Overlays`):

- **Setup:** Configure **Swath width** (`0.85 m` default), **Pattern** (`Serpentine` active sweep grid / `Perimeter` mode option), toggle **`Tap-to-Navigate`** (`GOTO` waypoint dispatch), and start **`Start coverage`**.
- **Safety:** Inspect live return-home status (`Connect to check`, Amber `Not ready: no route points`, or Green `Return home ready · N pts`), toggle **Virtual Geofence** polygon containment (paired with the top-header `Geofence 100 m` guard pill), and run **Simulation Tool → `Test RTH route`** (enabled only when **Connected + Disarmed + Stationary**).
- **Zones:** **`Draw coverage zone`**, **`Draw geofence`**, or auto-**`Detect river`** polygons (`3+` taps on map → `Undo` / `Finish` / `Cancel`).
- **Overlays:** Toggle turbidity **Heatmap**, **River Flow Vectors**, **PNR Ring**, and inspect the two-tone map path legend (`Cleaned` green / `Remaining` amber).

### Tab 3: `LOGS` (Pre-Launch Readiness & Mission Audit)
- **Pre-Launch Readiness:** One-line gate summary (`Connect to check readiness`, Amber `N checks failing`, or Green `Ready to launch`) paired with individual `GPS`, `IMU`, `Battery`, and `Motor temp` sensor health tiles (`— No data` when offline). Coverage launch stays blocked until every check passes on a live link.
- **Live Telemetry Table:** Right-aligned tabular values for boat unit, GPS fix, coordinates, distance home, heading, speed, turbidity, battery, driver temp, RTH sequence, and latency.
- **Mission Log:** Local SQLite audit feed translating operator events (`ARM`, `DISARM`, `E_STOP`, `RTH`, `CANCEL_RTH`, `ANCHOR`, `RELEASE_ANCHOR`, `SET_HOME`, `USB_CONNECT`, `DEMO_ON`, `DEMO_OFF`, `CLEAR_LOGS`, plus verbatim flash/sweep records) with timestamps. Supports **Export CSV** (passwords and owner phone digits are never written to logs or CSVs) and **Clear** (protected by confirmation prompt).

### Tab 4: `FIRMWARE` (Inline Update & Flashing Center)
- **Target & Board Selection:** Pick hardware edition (`Standard ESP32`, `4" Touch Display`, `7" Touch Display`), verify/override detected **Chip Variant** (`esp32`, `esp32s3`, `esp32c3`, `esp32s2`, `esp32c6`), and choose 4" screen driver (`DisplayProfileSelector`, shown when `4" Touch Display` is selected).
- **Version Grid, Release Notes & Downloads:** Shows `Downloaded for offline use` (cloud icon) and `Installed on boat` (chip icon, populated strictly after a live read—`Unknown` otherwise), full markdown release notes with GitHub links, and Card 3 **`DOWNLOADS`** (`Download firmware for offline use` and `Check for app updates`).
- **Sticky Flash Bar:** Pinned bar at the bottom of the panel showing progress, console log viewer, `Cancel`, and **`Hold to flash`** (`1.5 s` hold-to-confirm, disabled until a device is attached and edition/version are selected).

---

## 5. Emergency Stop & Quick Recovery Checklist

1. **Immediate Halt:** Tap red **`E-STOP (all motors)`** in the top-right corner (or press `Space` on Desktop, or tap **`STOP`** on an onboard 4"/7" boat touchscreen).
2. **Return to Dock:** Hold **`Return home`** for `1.5 s` (or let the boat's internal `5 s` signal-loss -> `30 s` loiter -> auto-RTH escalate automatically if Wi-Fi drops out of range).
3. **Manual Override Anytime:** Connecting and switching mode/joystick takes command smoothly once armed.
