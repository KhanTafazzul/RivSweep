#ifndef SENSORS_H
#define SENSORS_H

#include <Arduino.h>
#include <Wire.h>
#include <TinyGPS++.h>
#include <Adafruit_MPU6050.h>
#include <Adafruit_Sensor.h>
#include "config.h"

enum HeadlightMode {
    HL_AUTO,
    HL_ON,
    HL_OFF
};

class BoatSensors {
private:
    HardwareSerial gpsSerial;
    TinyGPSPlus gps;
    Adafruit_MPU6050 mpu;

    // Moving average for battery
    static const int BATTERY_SAMPLES = 10;
    float batterySamples[BATTERY_SAMPLES];
    int batterySampleIndex;
    float batterySum;

    // Gyro yaw integration
    float gyroZ_bias;
    float yawAngle;
    float currentYawRate;
    unsigned long lastImuMicros;

    // Headlight & Brake light state
    HeadlightMode headlightMode;
    bool headlightsActive;
    bool brakeLightsActive;
    bool hazardFlashState;
    unsigned long lastHazardToggle;

    // Thermal state
    float driverTempCelsius;
    bool thermalThrottleActive;
    uint8_t currentMaxPwm;

    // Environmental state
    float currentTurbidity;
    float currentBatteryVoltage;
    float currentBatteryPct;
    int currentLdrRaw;

public:
    BoatSensors() : 
        gpsSerial(1),
        batterySampleIndex(0),
        batterySum(0.0f),
        gyroZ_bias(0.0f),
        yawAngle(0.0f),
        currentYawRate(0.0f),
        lastImuMicros(0),
        headlightMode(HL_AUTO),
        headlightsActive(false),
        brakeLightsActive(false),
        hazardFlashState(false),
        lastHazardToggle(0),
        driverTempCelsius(25.0f),
        thermalThrottleActive(false),
        currentMaxPwm(255),
        currentTurbidity(0.0f),
        currentBatteryVoltage(12.0f),
        currentBatteryPct(100.0f),
        currentLdrRaw(2000)
    {
        for (int i = 0; i < BATTERY_SAMPLES; i++) {
            batterySamples[i] = 12.0f;
            batterySum += 12.0f;
        }
    }

    void begin() {
        // Pin Configurations
        pinMode(PIN_HEADLIGHTS, OUTPUT);
        digitalWrite(PIN_HEADLIGHTS, LOW);

        pinMode(PIN_BRAKELIGHTS, OUTPUT);
        digitalWrite(PIN_BRAKELIGHTS, LOW);

        pinMode(PIN_TURBIDITY, INPUT);
        pinMode(PIN_BATTERY_DIVIDER, INPUT);
        pinMode(PIN_LDR, INPUT);
        pinMode(PIN_NTC_THERMISTOR, INPUT);

        // Initialize GPS UART1
        gpsSerial.begin(GPS_BAUDRATE, SERIAL_8N1, PIN_GPS_RX, PIN_GPS_TX);

        // Initialize I2C for MPU-6050
        Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL, 400000);
        if (mpu.begin(MPU6050_I2C_ADDR, &Wire)) {
            mpu.setAccelerometerRange(MPU6050_RANGE_4_G);
            mpu.setGyroRange(MPU6050_RANGE_500_DEG);
            mpu.setFilterBandwidth(MPU6050_BAND_21_HZ);
            calibrateGyro();
        }

        lastImuMicros = micros();
    }

    void calibrateGyro() {
        float sumZ = 0;
        const int samples = 200;
        for (int i = 0; i < samples; i++) {
            sensors_event_t a, g, temp;
            mpu.getEvent(&a, &g, &temp);
            sumZ += g.gyro.z; // rad/s
            delay(5);
        }
        gyroZ_bias = sumZ / (float)samples;
    }

    // Call continuously in loop()
    void update(bool isDisconnected = false, bool isBraking = false) {
        // 1. Process GPS incoming characters
        while (gpsSerial.available() > 0) {
            gps.encode(gpsSerial.read());
        }

        // 2. Update IMU Gyro Yaw Integration
        unsigned long nowMicros = micros();
        float dt = (nowMicros - lastImuMicros) * 1e-6f;
        lastImuMicros = nowMicros;
        if (dt > 0.0f && dt < 0.2f) { // Protect against micros overflow or large delays
            sensors_event_t a, g, temp;
            if (mpu.getEvent(&a, &g, &temp)) {
                float correctedRateRad = g.gyro.z - gyroZ_bias;
                currentYawRate = correctedRateRad * 57.2957795f; // to deg/s
                yawAngle += currentYawRate * dt;

                // Normalize to [0, 360)
                while (yawAngle >= 360.0f) yawAngle -= 360.0f;
                while (yawAngle < 0.0f)   yawAngle += 360.0f;
            }
        }

        // 3. Update Analog Sensors (periodic sample)
        updateAnalogSensors();

        // 4. Update Lighting (Headlights & Rear Brake Lights + Hazard Failsafe)
        updateLighting(isDisconnected, isBraking);

        // 5. Thermal Throttling check
        updateThermalProtection();
    }

    void updateAnalogSensors() {
        // Battery Voltage Divider
        int rawBat = analogRead(PIN_BATTERY_DIVIDER);
        float pinVoltage = (rawBat / 4095.0f) * 3.3f;
        float actualVoltage = pinVoltage * BATTERY_DIVIDER_RATIO;

        // Moving average filter
        batterySum -= batterySamples[batterySampleIndex];
        batterySamples[batterySampleIndex] = actualVoltage;
        batterySum += actualVoltage;
        batterySampleIndex = (batterySampleIndex + 1) % BATTERY_SAMPLES;
        currentBatteryVoltage = batterySum / (float)BATTERY_SAMPLES;

        // Battery percentage calculation (3S LiPo: 10.5V to 12.6V)
        float pct = ((currentBatteryVoltage - BATTERY_MIN_V) / (BATTERY_MAX_V - BATTERY_MIN_V)) * 100.0f;
        currentBatteryPct = constrain(pct, 0.0f, 100.0f);

        // Turbidity Sensor (0 - 100 NTU Scale)
        // High voltage (clean water ~3.3V) -> 0 NTU
        // Low voltage (muddy water ~1.5V or less) -> 100 NTU
        int rawTurb = analogRead(PIN_TURBIDITY);
        float turbVolt = (rawTurb / 4095.0f) * 3.3f;
        float turbScale = (3.3f - turbVolt) * (100.0f / (3.3f - 1.5f));
        currentTurbidity = constrain(turbScale, 0.0f, 100.0f);

        // LDR Sensor (0 = dark, 4095 = bright)
        currentLdrRaw = analogRead(PIN_LDR);

        // 10k NTC Thermistor on BTS7960 heatsink (Steinhart-Hart equation)
        int rawNtc = analogRead(PIN_NTC_THERMISTOR);
        if (rawNtc > 0 && rawNtc < 4090) {
            float vNtc = (rawNtc / 4095.0f) * 3.3f;
            // Voltage divider: Vout = Vcc * (R_ntc / (R_balance + R_ntc))
            // R_ntc = R_balance * (Vout / (3.3 - Vout))
            float rNtc = NTC_R_BALANCE * (vNtc / (3.3f - vNtc + 1e-4f));
            float steinhart = rNtc / NTC_R0; // (R/Ro)
            steinhart = log(steinhart);      // ln(R/Ro)
            steinhart /= NTC_BETA;           // 1/B * ln(R/Ro)
            steinhart += 1.0f / NTC_ROOM_TEMP_K; // + (1/To)
            steinhart = 1.0f / steinhart;    // Invert
            driverTempCelsius = steinhart - 273.15f; // Convert Kelvin to Celsius
        }
    }

    void updateLighting(bool isDisconnected, bool isBraking) {
        if (isDisconnected) {
            // Hazard Failsafe: Automatically flash/strobe all lights ON/OFF every 500ms
            unsigned long now = millis();
            if (now - lastHazardToggle >= 500) {
                lastHazardToggle = now;
                hazardFlashState = !hazardFlashState;
            }
            headlightsActive = hazardFlashState;
            brakeLightsActive = hazardFlashState;
            digitalWrite(PIN_HEADLIGHTS, hazardFlashState ? HIGH : LOW);
            digitalWrite(PIN_BRAKELIGHTS, hazardFlashState ? HIGH : LOW);
            return;
        }

        // 1. Headlights logic (AUTO/ON/OFF)
        if (headlightMode == HL_ON) {
            headlightsActive = true;
        } else if (headlightMode == HL_OFF) {
            headlightsActive = false;
        } else { // HL_AUTO
            if (currentLdrRaw < LDR_DARK_THRESHOLD) {
                headlightsActive = true;
            } else if (currentLdrRaw > LDR_LIGHT_THRESHOLD) {
                headlightsActive = false;
            }
        }
        digitalWrite(PIN_HEADLIGHTS, headlightsActive ? HIGH : LOW);

        // 2. Rear Brake Lights (ON during braking/STOP)
        brakeLightsActive = isBraking;
        digitalWrite(PIN_BRAKELIGHTS, brakeLightsActive ? HIGH : LOW);
    }

    void updateThermalProtection() {
        if (!thermalThrottleActive && driverTempCelsius >= TEMP_THROTTLE_CELSIUS) {
            thermalThrottleActive = true;
            currentMaxPwm = 150; // Clamp motor PWM
        } else if (thermalThrottleActive && driverTempCelsius <= TEMP_RESTORE_CELSIUS) {
            thermalThrottleActive = false;
            currentMaxPwm = 255; // Restore full power
        }
    }

    // Setters
    void setHeadlightMode(const String& mode) {
        if (mode.equalsIgnoreCase("ON")) {
            headlightMode = HL_ON;
        } else if (mode.equalsIgnoreCase("OFF")) {
            headlightMode = HL_OFF;
        } else {
            headlightMode = HL_AUTO;
        }
    }

    // Getters
    bool hasGpsFix() const { return const_cast<TinyGPSPlus&>(gps).location.isValid() && const_cast<TinyGPSPlus&>(gps).location.age() < 2000; }
    double getLat() const { return const_cast<TinyGPSPlus&>(gps).location.lat(); }
    double getLng() const { return const_cast<TinyGPSPlus&>(gps).location.lng(); }
    float getSpeed() const { return (float)const_cast<TinyGPSPlus&>(gps).speed.mps(); } // m/s
    float getYaw() const { return yawAngle; }
    float getYawRate() const { return currentYawRate; }
    float getTurbidity() const { return currentTurbidity; }
    float getBatteryPct() const { return currentBatteryPct; }
    float getBatteryV() const { return currentBatteryVoltage; }
    float getDriverTemp() const { return driverTempCelsius; }
    bool isThermalThrottling() const { return thermalThrottleActive; }
    uint8_t getMaxMotorPwm() const { return currentMaxPwm; }
    bool areHeadlightsOn() const { return headlightsActive; }
    bool areBrakeLightsOn() const { return brakeLightsActive; }
    const char* getHeadlightModeStr() const {
        if (headlightMode == HL_ON) return "ON";
        if (headlightMode == HL_OFF) return "OFF";
        return "AUTO";
    }
};

extern BoatSensors sensors;

#endif // SENSORS_H
