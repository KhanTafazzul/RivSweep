#include <Arduino.h>
#include <WiFi.h>
#include <WebSocketsServer.h>
#include <WebServer.h>
#include <Update.h>
#include <Preferences.h>
#include <ArduinoJson.h>
#include <esp_ota_ops.h>

#include "config.h"
#include "crypto.h"
#include "sensors.h"
#include "navigation.h"
#include "display_ui.h"

// Instantiate Global Subsystems
BoatCrypto crypto;
BoatSensors sensors;
BoatNavigation nav;
Preferences prefs;
WebSocketsServer webSocket(WS_PORT);
WebServer server(80);

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
BoatDisplayUI displayUi;
#endif

// Runtime NVS Identity & Owner Profile
String g_boatName = DEFAULT_BOAT_NAME;
String g_softApSsid = AP_SSID;
String g_softApPass = AP_PASS;
String g_ownerName = DEFAULT_OWNER_NAME;
String g_ownerMobile = DEFAULT_OWNER_MOBILE;
String g_ownerWhatsapp = DEFAULT_OWNER_WA;
String g_ownerInstagram = DEFAULT_OWNER_IG;
String g_ownerEmail = DEFAULT_OWNER_EMAIL;
String g_displayProfile = "auto";
bool g_softApOk = false;

// Dual Serial Line Buffer & Telemetry Timing
String serialLineBuffer = "";
unsigned long lastTelemetryTime = 0;
unsigned long telemetryInterval = TELEMETRY_NORMAL_MS;
unsigned long bootTimestampMs = 0;
bool otaConfirmedValid = false;

// Forward Declarations
void handleWebSocketEvent(uint8_t num, WStype_t type, uint8_t * payload, size_t length);
void processCommand(const String& jsonStr);
void pollSerialCommands();
void broadcastTelemetry();
void setupOtaServer();
void loadNvsProfile();
void applySoftAp();
void checkOtaRollbackWatchdog();

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
void onDisplayTouchAction(const char* action) {
    if (strcmp(action, "STOP") == 0) {
        nav.setMode(MODE_STOP);
    } else if (strcmp(action, "RTH") == 0) {
        nav.setMode(MODE_RTH);
    } else if (strcmp(action, "ANCHOR") == 0) {
        nav.setMode(MODE_ANCHOR);
    } else if (strcmp(action, "CONVEYOR") == 0) {
        int next = (nav.getConveyorState() == 1) ? 0 : 1;
        nav.setConveyor(next);
    }
}
#endif

void loadNvsProfile() {
    prefs.begin("rivsweep", false);
    g_boatName = prefs.getString("boat_name", DEFAULT_BOAT_NAME);
    g_softApSsid = prefs.getString("ssid", AP_SSID);
    g_softApPass = prefs.getString("pass", AP_PASS);
    String savedPsk = prefs.getString("psk", AES_PRE_SHARED_KEY);
    if (savedPsk.length() > 0) {
        crypto.setKey(savedPsk.c_str());
    }
    g_ownerName = prefs.getString("owner_name", DEFAULT_OWNER_NAME);
    g_ownerMobile = prefs.getString("owner_mob", DEFAULT_OWNER_MOBILE);
    g_ownerWhatsapp = prefs.getString("owner_wa", DEFAULT_OWNER_WA);
    g_ownerInstagram = prefs.getString("owner_ig", DEFAULT_OWNER_IG);
    g_ownerEmail = prefs.getString("owner_email", DEFAULT_OWNER_EMAIL);
    g_displayProfile = prefs.getString("disp_prof", "auto");
}

void applySoftAp() {
    IPAddress local_ip(192, 168, 4, 1);
    IPAddress gateway(192, 168, 4, 1);
    IPAddress subnet(255, 255, 255, 0);

    WiFi.mode(WIFI_AP);
    WiFi.softAPConfig(local_ip, gateway, subnet);
    bool apStarted = WiFi.softAP(g_softApSsid.c_str(), g_softApPass.c_str(), AP_CHANNEL, 0, AP_MAX_CONN);
    g_softApOk = apStarted;
    if (apStarted) {
        Serial.printf("[WIFI] SoftAP '%s' active at %s:%d\n",
                      g_softApSsid.c_str(), WiFi.softAPIP().toString().c_str(), WS_PORT);
    } else {
        Serial.println("[WIFI ERROR] Failed to start SoftAP");
    }
}

void setup() {
    Serial.begin(115200);
    bootTimestampMs = millis();
    delay(400);
    Serial.println("\n[ESP32] Initializing Autonomous River-Cleaning Boat Controller...");

    loadNvsProfile();

    const esp_partition_t* running = esp_ota_get_running_partition();
    esp_ota_img_states_t otaState = ESP_OTA_IMG_UNDEFINED;
    if (running && esp_ota_get_state_partition(running, &otaState) == ESP_OK) {
        Serial.printf("[BOOT_CHECK] Active slot '%s' FW v%s (ota_state=%d)\n",
                      running->label, FIRMWARE_VERSION, (int)otaState);
        if (otaState != ESP_OTA_IMG_PENDING_VERIFY) {
            otaConfirmedValid = true;
        }
    } else {
        Serial.printf("[BOOT_CHECK] Boot FW v%s ready (boat=%s)\n",
                      FIRMWARE_VERSION, g_boatName.c_str());
        otaConfirmedValid = true;
    }

    // 1. Initialize Subsystems
    sensors.begin();
    nav.begin();

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
    displayUi.begin(g_displayProfile);
#endif

    // 2. Configure Wi-Fi SoftAP
    applySoftAp();

    // 3. Initialize WebSocket Server
    webSocket.begin();
    webSocket.onEvent(handleWebSocketEvent);
    Serial.println("[WEBSOCKET] Server listening on port 81");

    // 4. Initialize HTTP Wireless OTA Server
    setupOtaServer();
}

void checkOtaRollbackWatchdog() {
    if (otaConfirmedValid) return;
    if (millis() - bootTimestampMs >= 15000UL) {
        esp_err_t err = esp_ota_mark_app_valid_cancel_rollback();
        otaConfirmedValid = true;
        Serial.printf("[BOOT_CHECK] 15s watchdog passed (mark_valid=%d)\n", (int)err);
    }
}

void loop() {
    // 1. Service USB Serial JSON Bridge, WebSocket Engine & HTTP OTA Server
    pollSerialCommands();
    webSocket.loop();
    server.handleClient();
    checkOtaRollbackWatchdog();

    // 2. Sample Sensors (GPS serial, IMU delta integration, ADC channels, lighting & hazard failsafes)
    sensors.update(nav.isSignalLost(), nav.isBrakingActive());

    // 3. Step Deterministic Navigation & Failsafe Controller (PID, RTH, Anchor)
    nav.update();

    // 4. Periodic Broadcast of Telemetry Packet over USB Serial + WebSocket
    unsigned long now = millis();
    if (now - lastTelemetryTime >= telemetryInterval) {
        lastTelemetryTime = now;
        broadcastTelemetry();
    }

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
    DisplaySnapshot snap{
        g_boatName,
        g_softApSsid,
        g_softApPass,
        String(nav.getModeString()),
        String(nav.getRthStage()),
        String(FIRMWARE_VERSION),
        nav.getRthSeq(),
        (int)webSocket.connectedClients(),
        g_softApOk,
        sensors.isImuConnected(),
        sensors.isGpsConnected(),
        sensors.isBatteryConnected(),
        sensors.isTempConnected(),
        sensors.isTurbidityConnected(),
        sensors.getSensorErrorSummary(),
        sensors.hasGpsFix(),
        sensors.hasGpsFix() ? sensors.getLat() : 0.0,
        sensors.hasGpsFix() ? sensors.getLng() : 0.0,
        nav.getDistanceToHome(),
        sensors.getSpeed(),
        sensors.getYaw(),
        sensors.getTurbidity(),
        sensors.getBatteryPct(),
        sensors.getBatteryV(),
        sensors.getDriverTemp(),
        sensors.isThermalThrottling(),
        sensors.areHeadlightsOn(),
        nav.getConveyorState(),
        nav.isLimitEnabled(),
        nav.isLimitTriggered(),
        g_ownerName,
        g_ownerMobile,
        g_ownerWhatsapp,
        g_ownerInstagram,
        g_ownerEmail
    };
    displayUi.update(snap, onDisplayTouchAction);
#endif
}

void pollSerialCommands() {
    while (Serial.available() > 0) {
        char ch = (char)Serial.read();
        if (ch == '\r') continue;
        if (ch == '\n') {
            String trimmed = serialLineBuffer;
            serialLineBuffer = "";
            trimmed.trim();
            if (trimmed.startsWith("{")) {
                processCommand(trimmed);
            }
        } else if (serialLineBuffer.length() < 1536) {
            serialLineBuffer += ch;
        }
    }
}

void handleWebSocketEvent(uint8_t num, WStype_t type, uint8_t * payload, size_t length) {
    switch (type) {
        case WStype_DISCONNECTED:
            Serial.printf("[WS] Client [%u] Disconnected\n", num);
            break;

        case WStype_CONNECTED: {
            IPAddress ip = webSocket.remoteIP(num);
            Serial.printf("[WS] Client [%u] Connected from %s\n", num, ip.toString().c_str());
            nav.feedHeartbeat();
            break;
        }

        case WStype_TEXT: {
            String rawPayload = String((char*)payload);
            String decrypted = crypto.decryptMessage(rawPayload);
            if (decrypted.length() > 0) {
                processCommand(decrypted);
            }
            break;
        }

        default:
            break;
    }
}

void processCommand(const String& jsonStr) {
    StaticJsonDocument<1536> doc;
    DeserializationError error = deserializeJson(doc, jsonStr);
    if (error) {
        Serial.printf("[JSON] Parse error: %s\n", error.c_str());
        return;
    }

    if (!doc.containsKey("cmd")) return;
    const char* cmd = doc["cmd"];

    // Heartbeat Keep-Alive
    if (strcmp(cmd, "ping") == 0) {
        nav.feedHeartbeat();
        return;
    }

    // Manual Drive (Raw PWM): {"cmd":"manual","left":200,"right":-200}
    if (strcmp(cmd, "manual") == 0) {
        nav.feedHeartbeat();
        int left = doc["left"] | 0;
        int right = doc["right"] | 0;
        nav.setManualDrive(left, right);
        return;
    }

    // Normalized Drive Alias: {"cmd":"drive","x":0.0,"y":-1.0}
    if (strcmp(cmd, "drive") == 0) {
        nav.feedHeartbeat();
        float x = doc["x"] | 0.0f;
        float y = doc["y"] | 0.0f;
        int left = constrain((int)((-y + x) * 255.0f), -255, 255);
        int right = constrain((int)((-y - x) * 255.0f), -255, 255);
        nav.setManualDrive(left, right);
        return;
    }

    // Provision Boat NVS Identity, SoftAP & Owner About Page (USB / Wi-Fi)
    if (strcmp(cmd, "provision_boat") == 0 || strcmp(cmd, "set_nvs") == 0) {
        bool apChanged = false;
        const char* bName = doc["boat_name"] | (doc["name"] | "");
        if (strlen(bName) > 0) {
            g_boatName = String(bName);
            prefs.putString("boat_name", g_boatName);
        }
        const char* nextSsid = doc["ssid"] | "";
        if (strlen(nextSsid) > 0 && String(nextSsid) != g_softApSsid) {
            g_softApSsid = String(nextSsid);
            prefs.putString("ssid", g_softApSsid);
            apChanged = true;
        }
        const char* nextPass = doc["pass"] | "";
        if (strlen(nextPass) >= 8 && String(nextPass) != g_softApPass) {
            g_softApPass = String(nextPass);
            prefs.putString("pass", g_softApPass);
            apChanged = true;
        }
        const char* nextPsk = doc["psk"] | "";
        if (strlen(nextPsk) > 0) {
            prefs.putString("psk", String(nextPsk));
            crypto.setKey(nextPsk);
        }
        const char* oName = doc["owner_name"] | "";
        if (strlen(oName) > 0) {
            g_ownerName = String(oName);
            prefs.putString("owner_name", g_ownerName);
        }
        const char* oMob = doc["owner_mobile"] | "";
        if (strlen(oMob) > 0) {
            g_ownerMobile = String(oMob);
            prefs.putString("owner_mob", g_ownerMobile);
        }
        const char* oWa = doc["owner_whatsapp"] | "";
        if (strlen(oWa) > 0) {
            g_ownerWhatsapp = String(oWa);
            prefs.putString("owner_wa", g_ownerWhatsapp);
        }
        const char* oIg = doc["owner_instagram"] | "";
        if (strlen(oIg) > 0) {
            g_ownerInstagram = String(oIg);
            prefs.putString("owner_ig", g_ownerInstagram);
        }
        const char* oEmail = doc["owner_email"] | "";
        if (strlen(oEmail) > 0) {
            g_ownerEmail = String(oEmail);
            prefs.putString("owner_email", g_ownerEmail);
        }
        bool dispChanged = false;
        const char* dProf = doc["display_profile"] | "";
        if (strlen(dProf) > 0 && String(dProf) != g_displayProfile) {
            g_displayProfile = String(dProf);
            prefs.putString("disp_prof", g_displayProfile);
            dispChanged = true;
        }

        if (apChanged) {
            applySoftAp();
        }
#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
        displayUi.invalidate();
#endif
        Serial.printf("[BOOT_CHECK] Provisioned '%s' (AP=%s, disp=%s)\n",
                      g_boatName.c_str(), g_softApSsid.c_str(), g_displayProfile.c_str());
        if (dispChanged) {
            delay(250);
            ESP.restart();
        }
        return;
    }

    if (strcmp(cmd, "set_display_profile") == 0) {
        const char* dProf = doc["display_profile"] | "auto";
        String nextProf = String(dProf);
        if (nextProf.length() > 0 && nextProf != g_displayProfile) {
            g_displayProfile = nextProf;
            prefs.putString("disp_prof", g_displayProfile);
            Serial.printf("[DISPLAY] Profile saved '%s', rebooting...\n", g_displayProfile.c_str());
            delay(200);
            ESP.restart();
        }
        return;
    }

    // Rename Boat Live: {"cmd":"set_boat_name","boat_name":"RivSweep-02"}
    if (strcmp(cmd, "set_boat_name") == 0 || strcmp(cmd, "set_name") == 0) {
        const char* bName = doc["boat_name"] | (doc["name"] | "");
        if (strlen(bName) > 0) {
            g_boatName = String(bName);
            prefs.putString("boat_name", g_boatName);
#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
            displayUi.invalidate();
#endif
        }
        return;
    }

    // Conveyor Belt: {"cmd":"conveyor","state":1} (1=fwd, 0=stop, -1=rev)
    if (strcmp(cmd, "conveyor") == 0) {
        int state = doc["state"] | 0;
        nav.setConveyor(state);
        return;
    }

    // Set Home GPS: {"cmd":"set_home","lat":26.8467,"lng":80.9462}
    if (strcmp(cmd, "set_home") == 0) {
        double lat = doc["lat"] | (sensors.hasGpsFix() ? sensors.getLat() : 0.0);
        double lng = doc["lng"] | (sensors.hasGpsFix() ? sensors.getLng() : 0.0);
        nav.setHome(lat, lng);
        Serial.printf("[NAV] Home set to Lat: %.6f, Lng: %.6f\n", lat, lng);
        return;
    }

    // Safety Limits: {"cmd":"set_limits","enabled":true,"max_dist_m":100.0}
    if (strcmp(cmd, "set_limits") == 0) {
        bool enabled = doc["enabled"] | true;
        float maxDist = doc["max_dist_m"] | 100.0f;
        nav.setLimits(enabled, maxDist);
        Serial.printf("[NAV] Safety limit %s (max_dist = %.1fm)\n", enabled ? "ENABLED" : "DISABLED", maxDist);
        return;
    }

    // Sync RTH Reverse Route: {"cmd":"sync_rth_route","seq":14,"pts":[[26.8598,80.9542],...]}
    if (strcmp(cmd, "sync_rth_route") == 0) {
        int seq = doc["seq"] | 0;
        JsonArray ptsArray = doc["pts"].as<JsonArray>();
        int count = ptsArray.size();
        GpsCoord pts[MAX_SYNCED_WAYPOINTS];
        int validCount = 0;
        for (int i = 0; i < count && i < MAX_SYNCED_WAYPOINTS; i++) {
            JsonArray coord = ptsArray[i].as<JsonArray>();
            if (coord.size() >= 2) {
                double lat = coord[0];
                double lng = coord[1];
                pts[validCount++] = GpsCoord(lat, lng);
            }
        }
        nav.setSyncedRoute(seq, pts, validCount);
        Serial.printf("[NAV] Synced RTH route seq #%d with %d waypoints\n", seq, validCount);
        return;
    }

    // Go to Waypoint: {"cmd":"goto","lat":26.8470,"lng":80.9465}
    if (strcmp(cmd, "goto") == 0) {
        nav.feedHeartbeat();
        double lat = doc["lat"];
        double lng = doc["lng"];
        nav.setTargetWaypoint(lat, lng);
        Serial.printf("[NAV] GOTO command dispatched to Lat: %.6f, Lng: %.6f\n", lat, lng);
        return;
    }

    // Mode Switch: {"cmd":"mode","value":"MANUAL"|"ANCHOR"|"RTH"|"STOP"}
    if (strcmp(cmd, "mode") == 0) {
        nav.feedHeartbeat();
        const char* val = doc["value"] | "MANUAL";
        if (strcmp(val, "MANUAL") == 0) nav.setMode(MODE_MANUAL);
        else if (strcmp(val, "ANCHOR") == 0) nav.setMode(MODE_ANCHOR);
        else if (strcmp(val, "RTH") == 0) nav.setMode(MODE_RTH);
        else if (strcmp(val, "STOP") == 0) nav.setMode(MODE_STOP);
        return;
    }

    // Motor Trim Calibration: {"cmd":"set_trim","left":1.05,"right":0.95}
    if (strcmp(cmd, "set_trim") == 0) {
        float left = doc["left"] | 1.0f;
        float right = doc["right"] | 1.0f;
        nav.setTrim(left, right);
        Serial.printf("[NAV] Motor Trim adjusted: L=%.2f, R=%.2f\n", left, right);
        return;
    }

    // Headlights Control: {"cmd":"headlights","mode":"AUTO"|"ON"|"OFF"}
    if (strcmp(cmd, "headlights") == 0) {
        const char* modeStr = doc["mode"] | "AUTO";
        sensors.setHeadlightMode(String(modeStr));
        return;
    }

    // Eco Telemetry Polling: {"cmd":"eco","enabled":true}
    if (strcmp(cmd, "eco") == 0) {
        bool ecoEnabled = doc["enabled"] | false;
        telemetryInterval = ecoEnabled ? TELEMETRY_ECO_MS : TELEMETRY_NORMAL_MS;
        Serial.printf("[TELEMETRY] Eco mode: %s (interval = %lu ms)\n", ecoEnabled ? "ON" : "OFF", telemetryInterval);
        return;
    }
}

void broadcastTelemetry() {
    StaticJsonDocument<1024> doc;
    doc["boat_name"]        = g_boatName;
    doc["lat"]              = sensors.hasGpsFix() ? sensors.getLat() : 0.0;
    doc["lng"]              = sensors.hasGpsFix() ? sensors.getLng() : 0.0;
    doc["gps_fix"]          = sensors.hasGpsFix();
    doc["yaw"]              = round(sensors.getYaw() * 10.0) / 10.0;
    doc["speed"]            = round(sensors.getSpeed() * 100.0) / 100.0;
    doc["turbidity"]        = round(sensors.getTurbidity() * 10.0) / 10.0;
    doc["battery_pct"]      = round(sensors.getBatteryPct() * 10.0) / 10.0;
    doc["battery_v"]        = round(sensors.getBatteryV() * 10.0) / 10.0;
    doc["driver_temp"]      = round(sensors.getDriverTemp() * 10.0) / 10.0;
    doc["thermal_throttle"] = sensors.isThermalThrottling();
    doc["headlights"]       = sensors.areHeadlightsOn();
    doc["brakelights"]      = sensors.areBrakeLightsOn();
    doc["conveyor"]         = nav.getConveyorState();
    doc["mode"]             = nav.getModeString();
    doc["drifting"]         = nav.getDrifting();
    doc["jam_clearing"]     = nav.isJamClearing();
    doc["trim_l"]           = round(nav.getTrimLeft() * 100.0) / 100.0;
    doc["trim_r"]           = round(nav.getTrimRight() * 100.0) / 100.0;
    doc["rth_seq"]          = nav.getRthSeq();
    doc["rth_stage"]        = nav.getRthStage();
    doc["rth_wp_idx"]       = nav.getRthWpIndex();
    doc["rth_wp_total"]     = nav.getRthWpTotal();
    doc["dist_home"]        = round(nav.getDistanceToHome() * 10.0) / 10.0;
    doc["max_dist_m"]       = nav.getMaxDistance();
    doc["limit_enabled"]    = nav.isLimitEnabled();
    doc["limit_triggered"]  = nav.isLimitTriggered();
    doc["imu_ok"]           = sensors.isImuConnected();
    doc["gps_ok"]           = sensors.isGpsConnected();
    doc["batt_ok"]          = sensors.isBatteryConnected();
    doc["temp_ok"]          = sensors.isTempConnected();
    doc["turb_ok"]          = sensors.isTurbidityConnected();
    doc["sensor_err"]       = sensors.getSensorErrorSummary();
    doc["fw_ver"]           = FIRMWARE_VERSION;
    doc["display_profile"]  = g_displayProfile;
#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
    doc["display_driver"]   = displayUi.getActiveDriverName();
#else
    doc["display_driver"]   = "none";
#endif
    doc["chip"]             =
#if defined(CONFIG_IDF_TARGET_ESP32S3)
        "esp32s3";
#elif defined(CONFIG_IDF_TARGET_ESP32C3)
        "esp32c3";
#elif defined(CONFIG_IDF_TARGET_ESP32S2)
        "esp32s2";
#elif defined(CONFIG_IDF_TARGET_ESP32C6)
        "esp32c6";
#else
        "esp32";
#endif
    doc["variant"]          = ESP.getChipModel();
    doc["rev"]              = ESP.getChipRevision();
    doc["flash_mb"]         = (uint32_t)(ESP.getFlashChipSize() / 1048576UL);

    String jsonStr;
    serializeJson(doc, jsonStr);

    // 1. Always emit plaintext JSON over USB Serial bridge (115200 baud)
    Serial.println(jsonStr);

    // 2. Broadcast encrypted over WebSocket only when clients are connected
    if (webSocket.connectedClients() > 0) {
        String framePayload = crypto.encryptMessage(jsonStr);
        webSocket.broadcastTXT(framePayload);
    }
}

void setupOtaServer() {
    // GET /version: Query firmware version, board identity, and sketch memory
    server.on("/version", HTTP_GET, []() {
        StaticJsonDocument<384> doc;
        doc["fw_ver"] = FIRMWARE_VERSION;
        doc["boat_name"] = g_boatName;
        doc["chip"] =
#if defined(CONFIG_IDF_TARGET_ESP32S3)
            "esp32s3";
#elif defined(CONFIG_IDF_TARGET_ESP32C3)
            "esp32c3";
#elif defined(CONFIG_IDF_TARGET_ESP32S2)
            "esp32s2";
#elif defined(CONFIG_IDF_TARGET_ESP32C6)
            "esp32c6";
#else
            "esp32";
#endif
        doc["variant"] = ESP.getChipModel();
        doc["rev"] = ESP.getChipRevision();
        doc["flash_mb"] = (uint32_t)(ESP.getFlashChipSize() / 1048576UL);
        doc["board"] =
#if defined(DISPLAY_7INCH)
            "esp32-7inch";
#elif defined(DISPLAY_4INCH)
            "esp32-4inch";
#else
            "esp32";
#endif
        doc["display_profile"] = g_displayProfile;
#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)
        doc["display_driver"] = displayUi.getActiveDriverName();
#else
        doc["display_driver"] = "none";
#endif
        doc["free_sketch_space"] = ESP.getFreeSketchSpace();
        String resp;
        serializeJson(doc, resp);
        server.send(200, "application/json", resp);
    });

    // POST /ota: Wireless dual-bank multipart OTA firmware receiver
    server.on("/ota", HTTP_POST, []() {
        server.sendHeader("Connection", "close");
        if (Update.hasError()) {
            server.send(500, "application/json", "{\"status\":\"error\",\"msg\":\"OTA flash failed\"}");
        } else {
            server.send(200, "application/json", "{\"status\":\"ok\",\"rebooting\":true}");
            delay(500);
            ESP.restart();
        }
    }, []() {
        HTTPUpload& upload = server.upload();
        if (upload.status == UPLOAD_FILE_START) {
            Serial.printf("[OTA] Update Start: %s\n", upload.filename.c_str());
            nav.setMode(MODE_STOP);
            if (!Update.begin(UPDATE_SIZE_UNKNOWN)) {
                Update.printError(Serial);
            }
        } else if (upload.status == UPLOAD_FILE_WRITE) {
            if (Update.write(upload.buf, upload.currentSize) != upload.currentSize) {
                Update.printError(Serial);
            }
        } else if (upload.status == UPLOAD_FILE_END) {
            if (Update.end(true)) {
                Serial.printf("[OTA] Update Success: %u bytes. Rebooting in 500ms...\n", upload.totalSize);
            } else {
                Update.printError(Serial);
            }
        }
    });

    server.begin();
    Serial.println("[HTTP OTA] Server listening on port 80 at /version and /ota");
}
