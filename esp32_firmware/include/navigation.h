#ifndef NAVIGATION_H
#define NAVIGATION_H

#include <Arduino.h>
#include <math.h>
#include "config.h"
#include "sensors.h"

enum BoatMode {
    MODE_MANUAL,
    MODE_GOTO,
    MODE_ANCHOR,
    MODE_LOITER,
    MODE_RTH,
    MODE_STOP
};

struct GpsCoord {
    double lat;
    double lng;
    bool valid;

    GpsCoord() : lat(0.0), lng(0.0), valid(false) {}
    GpsCoord(double la, double ln) : lat(la), lng(ln), valid(true) {}
};

static const int MAX_SYNCED_WAYPOINTS = 28;
static const int MAX_LOCAL_TRAIL = 60;

class BoatNavigation {
private:
    BoatMode currentMode;
    BoatMode previousMode;

    // Waypoints
    GpsCoord homeLocation;
    GpsCoord targetWaypoint;
    GpsCoord anchorLocation;

    // 100m Max Safety Limit Enforcement
    bool limitEnabled;
    float maxDistanceMeters;
    bool limitTriggered;

    // Local 30-Second High-Res Rolling Breadcrumbs Bridge
    GpsCoord localTrail[MAX_LOCAL_TRAIL];
    int localTrailCount;
    unsigned long lastTrailTime;
    GpsCoord lastTrailCoord;

    // Adaptive Synced Reverse River Route
    GpsCoord syncedRoute[MAX_SYNCED_WAYPOINTS];
    int syncedRouteCount;
    int rthSeq;

    // Two-Stage Offline RTH State Machine
    String rthStage; // "IDLE", "BRIDGE_30S", "RIVER_ROUTE", "DIRECT"
    int currentTrailIdx;
    int currentRouteWp;

    // Motor Trim Multipliers
    float trimLeft;
    float trimRight;

    // Conveyor State: 1 = FWD, 0 = STOP, -1 = REV
    int conveyorState;

    // PID Heading Controller
    float Kp;
    float Ki;
    float Kd;
    float integralError;
    float maxIntegral;
    float previousError;
    unsigned long lastPidTime;

    // Jam Detection State
    bool jamClearing;
    unsigned long jamStartTime;
    unsigned long jamDetectedTime;
    static const unsigned long JAM_BURST_MS = 2000;
    static const unsigned long JAM_CONFIRM_MS = 2500;

    // Failsafe & Heartbeat Timers
    unsigned long lastHeartbeatTime;
    unsigned long loiterStartTime;
    bool isDrifting;

    // Manual requested motor PWMs
    int manualLeftReq;
    int manualRightReq;

public:
    BoatNavigation() :
        currentMode(MODE_MANUAL),
        previousMode(MODE_MANUAL),
        limitEnabled(true),
        maxDistanceMeters(100.0f),
        limitTriggered(false),
        localTrailCount(0),
        lastTrailTime(0),
        syncedRouteCount(0),
        rthSeq(0),
        rthStage("IDLE"),
        currentTrailIdx(0),
        currentRouteWp(0),
        trimLeft(1.0f),
        trimRight(1.0f),
        conveyorState(0),
        Kp(1.8f),
        Ki(0.12f),
        Kd(0.45f),
        integralError(0.0f),
        maxIntegral(80.0f),
        previousError(0.0f),
        lastPidTime(0),
        jamClearing(false),
        jamStartTime(0),
        jamDetectedTime(0),
        lastHeartbeatTime(0),
        loiterStartTime(0),
        isDrifting(false),
        manualLeftReq(0),
        manualRightReq(0)
    {}

    void begin() {
        // Setup LEDC PWM Channels for Motors
#if defined(ESP_ARDUINO_VERSION_MAJOR) && (ESP_ARDUINO_VERSION_MAJOR >= 3)
        ledcAttach(PIN_LEFT_RPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttach(PIN_LEFT_LPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttach(PIN_RIGHT_RPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttach(PIN_RIGHT_LPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttach(PIN_CONVEYOR_FWD, PWM_FREQ, PWM_RESOLUTION);
        ledcAttach(PIN_CONVEYOR_REV, PWM_FREQ, PWM_RESOLUTION);
#else
        ledcSetup(CH_LEFT_RPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_LEFT_RPWM, CH_LEFT_RPWM);

        ledcSetup(CH_LEFT_LPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_LEFT_LPWM, CH_LEFT_LPWM);

        ledcSetup(CH_RIGHT_RPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_RIGHT_RPWM, CH_RIGHT_RPWM);

        ledcSetup(CH_RIGHT_LPWM, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_RIGHT_LPWM, CH_RIGHT_LPWM);

        ledcSetup(CH_CONVEYOR_FWD, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_CONVEYOR_FWD, CH_CONVEYOR_FWD);

        ledcSetup(CH_CONVEYOR_REV, PWM_FREQ, PWM_RESOLUTION);
        ledcAttachPin(PIN_CONVEYOR_REV, CH_CONVEYOR_REV);
#endif

        stopAllMotors();
        lastHeartbeatTime = millis();
        lastPidTime = millis();
    }

    void setTrim(float left, float right) {
        trimLeft = constrain(left, 0.5f, 1.5f);
        trimRight = constrain(right, 0.5f, 1.5f);
    }

    void setConveyor(int state) {
        conveyorState = constrain(state, -1, 1);
        applyConveyorPwm(conveyorState);
    }

    void setHome(double lat, double lng) {
        homeLocation = GpsCoord(lat, lng);
    }

    void setLimits(bool enabled, float maxDist) {
        limitEnabled = enabled;
        maxDistanceMeters = maxDist;
        if (!enabled) {
            limitTriggered = false;
        }
    }

    void setSyncedRoute(int seq, const GpsCoord* pts, int count) {
        rthSeq = seq;
        syncedRouteCount = (count > MAX_SYNCED_WAYPOINTS) ? MAX_SYNCED_WAYPOINTS : count;
        for (int i = 0; i < syncedRouteCount; i++) {
            syncedRoute[i] = pts[i];
        }
        localTrailCount = 0;
    }

    void recordBreadcrumb(double lat, double lng) {
        unsigned long now = millis();
        if (localTrailCount == 0) {
            localTrail[0] = GpsCoord(lat, lng);
            localTrailCount = 1;
            lastTrailCoord = localTrail[0];
            lastTrailTime = now;
            return;
        }

        double d = haversineMeters(lat, lng, lastTrailCoord.lat, lastTrailCoord.lng);
        if (d >= 4.0 || ((now - lastTrailTime >= 3000) && d >= 1.0)) {
            if (localTrailCount < MAX_LOCAL_TRAIL) {
                localTrail[localTrailCount++] = GpsCoord(lat, lng);
            } else {
                for (int i = 0; i < MAX_LOCAL_TRAIL - 1; i++) {
                    localTrail[i] = localTrail[i + 1];
                }
                localTrail[MAX_LOCAL_TRAIL - 1] = GpsCoord(lat, lng);
            }
            lastTrailCoord = GpsCoord(lat, lng);
            lastTrailTime = now;
        }
    }

    void setTargetWaypoint(double lat, double lng) {
        targetWaypoint = GpsCoord(lat, lng);
        currentMode = MODE_GOTO;
        resetPid();
    }

    void setMode(BoatMode mode) {
        if (mode == currentMode) return;

        if (mode == MODE_ANCHOR) {
            if (sensors.hasGpsFix()) {
                anchorLocation = GpsCoord(sensors.getLat(), sensors.getLng());
            }
            isDrifting = false;
        }

        if (mode == MODE_RTH) {
            if (localTrailCount > 0) {
                rthStage = "BRIDGE_30S";
                currentTrailIdx = localTrailCount - 1;
            } else if (syncedRouteCount > 0) {
                rthStage = "RIVER_ROUTE";
                currentRouteWp = 0;
            } else {
                rthStage = "DIRECT";
            }
        } else {
            if (currentMode == MODE_RTH) {
                rthStage = "IDLE";
            }
        }

        if (mode == MODE_STOP) {
            stopAllMotors();
        }

        resetPid();
        previousMode = currentMode;
        currentMode = mode;
    }

    void feedHeartbeat() {
        lastHeartbeatTime = millis();
        if (currentMode == MODE_LOITER) {
            // Reconnected within loiter period, resume previous active mode
            setMode(previousMode == MODE_LOITER ? MODE_MANUAL : previousMode);
        }
    }

    void setManualDrive(int leftPwm, int rightPwm) {
        manualLeftReq = constrain(leftPwm, -255, 255);
        manualRightReq = constrain(rightPwm, -255, 255);
        if (currentMode != MODE_MANUAL) {
            currentMode = MODE_MANUAL;
        }
    }

    void update() {
        unsigned long now = millis();
        double currLat = sensors.hasGpsFix() ? sensors.getLat() : 0.0;
        double currLng = sensors.hasGpsFix() ? sensors.getLng() : 0.0;

        // 0. High-Resolution Rolling Breadcrumb Recording
        if (sensors.hasGpsFix() && (currentMode == MODE_MANUAL || currentMode == MODE_GOTO)) {
            if (sensors.getSpeed() > 0.15 || manualLeftReq != 0 || manualRightReq != 0) {
                recordBreadcrumb(currLat, currLng);
            }
        }

        // 1. 100m Safety Limit Enforcement
        if (limitEnabled && sensors.hasGpsFix() && homeLocation.valid) {
            double distHome = haversineMeters(currLat, currLng, homeLocation.lat, homeLocation.lng);
            if (distHome >= maxDistanceMeters) {
                limitTriggered = true;
                if (currentMode != MODE_ANCHOR && currentMode != MODE_RTH && currentMode != MODE_STOP) {
                    anchorLocation = GpsCoord(currLat, currLng);
                    setMode(MODE_ANCHOR);
                }
            } else {
                limitTriggered = false;
            }
        } else {
            limitTriggered = false;
        }

        // 2. Low Battery Auto-RTH Failsafe
        if (sensors.getBatteryPct() <= BATTERY_RTH_THRESHOLD && currentMode != MODE_RTH && currentMode != MODE_ANCHOR) {
            if (homeLocation.valid) {
                setMode(MODE_RTH);
            }
        }

        // 3. Signal-Loss Heartbeat Failsafe
        if (now - lastHeartbeatTime > HEARTBEAT_TIMEOUT_MS) {
            if (currentMode != MODE_LOITER && currentMode != MODE_RTH && currentMode != MODE_STOP) {
                previousMode = currentMode;
                currentMode = MODE_LOITER;
                loiterStartTime = now;
                stopAllMotors();
            } else if (currentMode == MODE_LOITER) {
                // Check if loiter duration (30s) expired without reconnect
                if (now - loiterStartTime > LOITER_DURATION_MS) {
                    if (homeLocation.valid) {
                        setMode(MODE_RTH);
                    } else {
                        setMode(MODE_STOP);
                    }
                }
            }
        }

        // 4. Jam Clearing Routine Check
        if (jamClearing) {
            if (now - jamStartTime < JAM_BURST_MS) {
                // Apply 2-second full-reverse burst to both differential paddles & conveyor
                applyMotorPwm(-180, -180);
                applyConveyorPwm(-1);
                return;
            } else {
                // Jam clearing finished
                jamClearing = false;
                resetPid();
                applyConveyorPwm(conveyorState);
            }
        }

        // 5. State Machine Execution
        switch (currentMode) {
            case MODE_MANUAL:
                driveDifferential(manualLeftReq, manualRightReq);
                break;

            case MODE_GOTO:
                navigateToward(targetWaypoint, false);
                break;

            case MODE_RTH:
                handleRthMode();
                break;

            case MODE_ANCHOR:
                handleAnchorMode();
                break;

            case MODE_LOITER:
                // Stop forward momentum, hold current position
                driveDifferential(0, 0);
                break;

            case MODE_STOP:
            default:
                stopAllMotors();
                break;
        }
    }

private:
    void handleRthMode() {
        if (!sensors.hasGpsFix()) {
            stopAllMotors();
            return;
        }

        double currLat = sensors.getLat();
        double currLng = sensors.getLng();

        if (rthStage == "BRIDGE_30S") {
            if (currentTrailIdx >= 0 && currentTrailIdx < localTrailCount) {
                GpsCoord target = localTrail[currentTrailIdx];
                double dist = haversineMeters(currLat, currLng, target.lat, target.lng);
                if (dist <= WAYPOINT_ARRIVE_DIST) {
                    currentTrailIdx--;
                    if (currentTrailIdx < 0) {
                        // Bridge complete, switch to synced river route
                        if (syncedRouteCount > 0) {
                            rthStage = "RIVER_ROUTE";
                            currentRouteWp = 0;
                        } else {
                            rthStage = "DIRECT";
                        }
                    }
                } else {
                    navigateToward(target, false);
                }
            } else {
                if (syncedRouteCount > 0) {
                    rthStage = "RIVER_ROUTE";
                    currentRouteWp = 0;
                } else {
                    rthStage = "DIRECT";
                }
            }
        } else if (rthStage == "RIVER_ROUTE") {
            if (currentRouteWp < syncedRouteCount) {
                GpsCoord target = syncedRoute[currentRouteWp];
                double dist = haversineMeters(currLat, currLng, target.lat, target.lng);
                if (dist <= WAYPOINT_ARRIVE_DIST) {
                    currentRouteWp++;
                    if (currentRouteWp >= syncedRouteCount) {
                        // Reached dock at end of reverse river route!
                        stopAllMotors();
                        setMode(MODE_ANCHOR);
                        rthStage = "IDLE";
                        return;
                    }
                }
                navigateToward(target, false);
            } else {
                navigateToward(homeLocation, true);
            }
        } else {
            // DIRECT straight to home
            navigateToward(homeLocation, true);
        }
    }
    void navigateToward(const GpsCoord& destination, bool isRth) {
        if (!sensors.hasGpsFix() || !destination.valid) {
            stopAllMotors();
            return;
        }

        double currLat = sensors.getLat();
        double currLng = sensors.getLng();

        double dist = haversineMeters(currLat, currLng, destination.lat, destination.lng);
        if (dist <= WAYPOINT_ARRIVE_DIST) {
            stopAllMotors();
            if (isRth) {
                setMode(MODE_ANCHOR);
            }
            return;
        }

        double desiredBearing = calculateBearing(currLat, currLng, destination.lat, destination.lng);
        float currentYaw = sensors.getYaw();
        float headingError = shortestAngleDiff((float)desiredBearing, currentYaw);

        float pidTurn = computePid(headingError);

        // Cruise speed proportional to distance, slowed when turning sharply
        int basePwm = (dist > 10.0) ? 190 : 130;
        if (fabs(headingError) > 45.0f) {
            basePwm = 90; // slow down in hard turns
        }

        int left = basePwm + (int)pidTurn;
        int right = basePwm - (int)pidTurn;

        driveDifferential(left, right);
        checkJamCondition(true);
    }

    void handleAnchorMode() {
        if (!sensors.hasGpsFix() || !anchorLocation.valid) {
            stopAllMotors();
            isDrifting = false;
            return;
        }

        double currLat = sensors.getLat();
        double currLng = sensors.getLng();
        double driftDist = haversineMeters(currLat, currLng, anchorLocation.lat, anchorLocation.lng);

        if (driftDist > ANCHOR_DRIFT_DIST) {
            isDrifting = true;
            // Drive back toward the anchor coordinate
            double desiredBearing = calculateBearing(currLat, currLng, anchorLocation.lat, anchorLocation.lng);
            float headingError = shortestAngleDiff((float)desiredBearing, sensors.getYaw());
            float pidTurn = computePid(headingError);

            int basePwm = 140;
            int left = basePwm + (int)pidTurn;
            int right = basePwm - (int)pidTurn;
            driveDifferential(left, right);
        } else {
            // Drift is corrected or within parking circle
            isDrifting = false;
            stopAllMotors();
            resetPid();
        }
    }

    float computePid(float error) {
        unsigned long now = millis();
        float dt = (now - lastPidTime) * 0.001f;
        if (dt <= 0.0f || dt > 0.5f) dt = 0.02f;
        lastPidTime = now;

        // Proportional
        float pTerm = Kp * error;

        // Integral with anti-windup clamp
        integralError += error * dt;
        integralError = constrain(integralError, -maxIntegral, maxIntegral);
        float iTerm = Ki * integralError;

        // Derivative
        float dTerm = Kd * ((error - previousError) / dt);
        previousError = error;

        float output = pTerm + iTerm + dTerm;
        return constrain(output, -120.0f, 120.0f);
    }

    void checkJamCondition(bool drivingActive) {
        if (!drivingActive) {
            jamDetectedTime = 0;
            return;
        }

        // Condition: Integral term at anti-windup ceiling AND yaw rate near zero
        bool isWindupMax = (fabs(integralError) >= (maxIntegral - 1.0f));
        bool isZeroYawRate = (fabs(sensors.getYawRate()) < 2.0f);

        if (isWindupMax && isZeroYawRate) {
            if (jamDetectedTime == 0) {
                jamDetectedTime = millis();
            } else if (millis() - jamDetectedTime > JAM_CONFIRM_MS) {
                // Trigger 2-second full-reverse burst
                jamClearing = true;
                jamStartTime = millis();
                jamDetectedTime = 0;
            }
        } else {
            jamDetectedTime = 0;
        }
    }

    void driveDifferential(int left, int right) {
        // Apply motor trim multipliers
        float adjLeft = (float)left * trimLeft;
        float adjRight = (float)right * trimRight;

        // Constrain to thermal-throttled limit
        uint8_t maxPwm = sensors.getMaxMotorPwm();
        int finalLeft = constrain((int)adjLeft, -maxPwm, maxPwm);
        int finalRight = constrain((int)adjRight, -maxPwm, maxPwm);

        applyMotorPwm(finalLeft, finalRight);
    }

    void writePwm(uint8_t pin, uint8_t ch, uint32_t val) {
#if defined(ESP_ARDUINO_VERSION_MAJOR) && (ESP_ARDUINO_VERSION_MAJOR >= 3)
        ledcWrite(pin, val);
#else
        ledcWrite(ch, val);
#endif
    }

    void applyMotorPwm(int left, int right) {
        // Left Motor BTS7960
        if (left > 0) {
            writePwm(PIN_LEFT_RPWM, CH_LEFT_RPWM, left);
            writePwm(PIN_LEFT_LPWM, CH_LEFT_LPWM, 0);
        } else if (left < 0) {
            writePwm(PIN_LEFT_RPWM, CH_LEFT_RPWM, 0);
            writePwm(PIN_LEFT_LPWM, CH_LEFT_LPWM, -left);
        } else {
            writePwm(PIN_LEFT_RPWM, CH_LEFT_RPWM, 0);
            writePwm(PIN_LEFT_LPWM, CH_LEFT_LPWM, 0);
        }

        // Right Motor BTS7960
        if (right > 0) {
            writePwm(PIN_RIGHT_RPWM, CH_RIGHT_RPWM, right);
            writePwm(PIN_RIGHT_LPWM, CH_RIGHT_LPWM, 0);
        } else if (right < 0) {
            writePwm(PIN_RIGHT_RPWM, CH_RIGHT_RPWM, 0);
            writePwm(PIN_RIGHT_LPWM, CH_RIGHT_LPWM, -right);
        } else {
            writePwm(PIN_RIGHT_RPWM, CH_RIGHT_RPWM, 0);
            writePwm(PIN_RIGHT_LPWM, CH_RIGHT_LPWM, 0);
        }
    }

    void applyConveyorPwm(int state) {
        if (state == 1) { // Forward
            writePwm(PIN_CONVEYOR_FWD, CH_CONVEYOR_FWD, 255);
            writePwm(PIN_CONVEYOR_REV, CH_CONVEYOR_REV, 0);
        } else if (state == -1) { // Reverse
            writePwm(PIN_CONVEYOR_FWD, CH_CONVEYOR_FWD, 0);
            writePwm(PIN_CONVEYOR_REV, CH_CONVEYOR_REV, 255);
        } else { // Stop
            writePwm(PIN_CONVEYOR_FWD, CH_CONVEYOR_FWD, 0);
            writePwm(PIN_CONVEYOR_REV, CH_CONVEYOR_REV, 0);
        }
    }

    void stopAllMotors() {
        applyMotorPwm(0, 0);
        manualLeftReq = 0;
        manualRightReq = 0;
    }

    void resetPid() {
        integralError = 0.0f;
        previousError = 0.0f;
        lastPidTime = millis();
        jamDetectedTime = 0;
    }

public:
    static double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
        double dLat = (lat2 - lat1) * DEG_TO_RAD;
        double dLon = (lon2 - lon1) * DEG_TO_RAD;
        double a = sin(dLat / 2.0) * sin(dLat / 2.0) +
                   cos(lat1 * DEG_TO_RAD) * cos(lat2 * DEG_TO_RAD) *
                   sin(dLon / 2.0) * sin(dLon / 2.0);
        double c = 2.0 * atan2(sqrt(a), sqrt(1.0 - a));
        return 6371000.0 * c;
    }

    static double calculateBearing(double lat1, double lon1, double lat2, double lon2) {
        double lat1Rad = lat1 * DEG_TO_RAD;
        double lat2Rad = lat2 * DEG_TO_RAD;
        double dLonRad = (lon2 - lon1) * DEG_TO_RAD;

        double y = sin(dLonRad) * cos(lat2Rad);
        double x = cos(lat1Rad) * sin(lat2Rad) - sin(lat1Rad) * cos(lat2Rad) * cos(dLonRad);
        double bearingRad = atan2(y, x);
        double bearingDeg = bearingRad * RAD_TO_DEG;
        if (bearingDeg < 0.0) bearingDeg += 360.0;
        return bearingDeg;
    }

    static float shortestAngleDiff(float target, float current) {
        float diff = target - current;
        while (diff > 180.0f)  diff -= 360.0f;
        while (diff < -180.0f) diff += 360.0f;
        return diff;
    }

    // Getters
    BoatMode getMode() const { return currentMode; }
    const char* getModeString() const {
        switch (currentMode) {
            case MODE_MANUAL: return "MANUAL";
            case MODE_GOTO:   return "GOTO";
            case MODE_ANCHOR: return "ANCHOR";
            case MODE_LOITER: return "LOITER";
            case MODE_RTH:    return "RTH";
            case MODE_STOP:   return "STOP";
        }
        return "MANUAL";
    }
    bool isJamClearing() const { return jamClearing; }
    bool isBrakingActive() const {
        if (currentMode == MODE_STOP) return true;
        if (currentMode == MODE_MANUAL && (manualLeftReq < 0 || manualRightReq < 0)) return true;
        return false;
    }
    bool isSignalLost() const {
        return (millis() - lastHeartbeatTime > HEARTBEAT_TIMEOUT_MS) || (currentMode == MODE_LOITER);
    }
    bool getDrifting() const { return isDrifting; }
    int getConveyorState() const { return conveyorState; }
    float getTrimLeft() const { return trimLeft; }
    float getTrimRight() const { return trimRight; }

    int getRthSeq() const { return rthSeq; }
    const char* getRthStage() const { return rthStage.c_str(); }
    int getRthWpIndex() const {
        if (rthStage == "BRIDGE_30S") return (localTrailCount > 0 ? (localTrailCount - 1 - currentTrailIdx) : 0);
        if (rthStage == "RIVER_ROUTE") return currentRouteWp;
        return 0;
    }
    int getRthWpTotal() const {
        if (rthStage == "BRIDGE_30S") return localTrailCount;
        if (rthStage == "RIVER_ROUTE") return syncedRouteCount;
        return 0;
    }
    double getDistanceToHome() const {
        if (!sensors.hasGpsFix() || !homeLocation.valid) return 0.0;
        return haversineMeters(sensors.getLat(), sensors.getLng(), homeLocation.lat, homeLocation.lng);
    }
    float getMaxDistance() const { return maxDistanceMeters; }
    bool isLimitEnabled() const { return limitEnabled; }
    bool isLimitTriggered() const { return limitTriggered; }
};

extern BoatNavigation nav;

#endif // NAVIGATION_H
