#include <Arduino.h>
#include <WiFi.h>
#include <WebSocketsServer.h>
#include <WebServer.h>
#include <Update.h>
#include <ArduinoJson.h>

#include "config.h"
#include "crypto.h"
#include "sensors.h"
#include "navigation.h"

// Instantiate Global Subsystems
BoatCrypto crypto;
BoatSensors sensors;
BoatNavigation nav;
WebSocketsServer webSocket(WS_PORT);
WebServer server(80);

// Telemetry Timing State
unsigned long lastTelemetryTime = 0;
unsigned long telemetryInterval = TELEMETRY_NORMAL_MS;

// Forward Declarations
void handleWebSocketEvent(uint8_t num, WStype_t type, uint8_t * payload, size_t length);
void processCommand(const String& jsonStr);
void broadcastTelemetry();
void setupOtaServer();

void setup() {
    Serial.begin(115200);
    delay(500);
    Serial.println("\n[ESP32] Initializing Autonomous River-Cleaning Boat Controller...");

    // 1. Initialize Subsystems
    sensors.begin();
    nav.begin();

    // 2. Configure Wi-Fi SoftAP
    IPAddress local_ip(192, 168, 4, 1);
    IPAddress gateway(192, 168, 4, 1);
    IPAddress subnet(255, 255, 255, 0);

    WiFi.mode(WIFI_AP);
    WiFi.softAPConfig(local_ip, gateway, subnet);
    bool apStarted = WiFi.softAP(AP_SSID, AP_PASS, AP_CHANNEL, 0, AP_MAX_CONN);

    if (apStarted) {
        Serial.printf("[WIFI] SoftAP '%s' active at %s:%d\n", AP_SSID, WiFi.softAPIP().toString().c_str(), WS_PORT);
    } else {
        Serial.println("[WIFI ERROR] Failed to start SoftAP");
    }

    // 3. Initialize WebSocket Server
    webSocket.begin();
    webSocket.onEvent(handleWebSocketEvent);
    Serial.println("[WEBSOCKET] Server listening on port 81");

    // 4. Initialize HTTP Wireless OTA Server
    setupOtaServer();
}

void loop() {
    // 1. Service WebSocket Network Engine & HTTP OTA Server
    webSocket.loop();
    server.handleClient();

    // 2. Sample Sensors (GPS serial, IMU delta integration, ADC channels, lighting & hazard failsafes)
    sensors.update(nav.isSignalLost(), nav.isBrakingActive());

    // 3. Step Deterministic Navigation & Failsafe Controller (PID, RTH, Anchor)
    nav.update();

    // 4. Periodic Broadcast of Encrypted Telemetry Packet
    unsigned long now = millis();
    if (now - lastTelemetryTime >= telemetryInterval) {
        lastTelemetryTime = now;
        broadcastTelemetry();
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
            // Immediately feed heartbeat so boat doesn't trigger failsafe during handshake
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
    StaticJsonDocument<1024> doc;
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

    // Manual Drive Command: {"cmd":"manual","left":200,"right":-200}
    if (strcmp(cmd, "manual") == 0) {
        nav.feedHeartbeat();
        int left = doc["left"] | 0;
        int right = doc["right"] | 0;
        nav.setManualDrive(left, right);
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

    // Sync RTH Reverse Route: {"cmd":"sync_rth_route","seq":14,"pts":[[26.8598,80.9542],[26.8595,80.9538]]}
    if (strcmp(cmd, "sync_rth_route") == 0) {
        int seq = doc["seq"] | 0;
        JsonArray ptsArray = doc["pts"].as<JsonArray>();
        int count = ptsArray.size();
        GpsCoord pts[25];
        int validCount = 0;
        for (int i = 0; i < count && i < 25; i++) {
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
    // Only broadcast if at least 1 WebSocket client is connected
    if (webSocket.connectedClients() == 0) {
        return;
    }

    StaticJsonDocument<768> doc;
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
    doc["fw_ver"]           = FIRMWARE_VERSION;

    String jsonStr;
    serializeJson(doc, jsonStr);

    String framePayload = crypto.encryptMessage(jsonStr);
    webSocket.broadcastTXT(framePayload);
}

void setupOtaServer() {
    // GET /version: Query firmware version, board identity, and sketch memory
    server.on("/version", HTTP_GET, []() {
        StaticJsonDocument<256> doc;
        doc["fw_ver"] = FIRMWARE_VERSION;
        doc["board"] = "esp32";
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
            // Safety Interlock: Cut motors to STOP immediately so propellers never spin unattended during update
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
