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

    // Environmental & hardware health state (strictly real readings)
    float currentTurbidity;
    float currentBatteryVoltage;
    float currentBatteryPct;
    int currentLdrRaw;
    bool imuConnected;
    bool gpsConnected;
    bool batteryConnected;
    bool tempConnected;
    bool turbidityConnected;
    bool batteryBufferPrimed;
    unsigned long lastGpsByteMs;

    static void sampleAdcStats(uint8_t pin, int& outAvg, int& outSpread) {
        long sum = 0;
        int minV = 4096;
        int maxV = 0;
        for (int i = 0; i < 8; i++) {
            int v = analogRead(pin);
            sum += v;
            if (v < minV) minV = v;
            if (v > maxV) maxV = v;
            delayMicroseconds(150);
        }
        outAvg = (int)(sum / 8);
        outSpread = maxV - minV;
    }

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
        driverTempCelsius(0.0f),
        thermalThrottleActive(false),
        currentMaxPwm(255),
        currentTurbidity(0.0f),
        currentBatteryVoltage(0.0f),
        currentBatteryPct(0.0f),
        currentLdrRaw(2000),
        imuConnected(false),
        gpsConnected(false),
        batteryConnected(false),
        tempConnected(false),
        turbidityConnected(false),
        batteryBufferPrimed(false),
        lastGpsByteMs(0)
    {
        for (int i = 0; i < BATTERY_SAMPLES; i++) {
            batterySamples[i] = 0.0f;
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
            imuConnected = true;
            mpu.setAccelerometerRange(MPU6050_RANGE_4_G);
            mpu.setGyroRange(MPU6050_RANGE_500_DEG);
            mpu.setFilterBandwidth(MPU6050_BAND_21_HZ);
            calibrateGyro();
        } else {
            imuConnected = false;
            yawAngle = 0.0f;
            currentYawRate = 0.0f;
        }

        lastImuMicros = micros();
    }

    void calibrateGyro() {
        if (!imuConnected) return;
        float sumZ = 0;
        const int samples = 200;
        int validSamples = 0;
        for (int i = 0; i < samples; i++) {
            sensors_event_t a, g, temp;
            if (mpu.getEvent(&a, &g, &temp)) {
                sumZ += g.gyro.z; // rad/s
                validSamples++;
            }
            delay(5);
        }
        if (validSamples > 0) {
            gyroZ_bias = sumZ / (float)validSamples;
        }
    }

    // Call continuously in loop()
    void update(bool isDisconnected = false, bool isBraking = false) {
        // 1. Process GPS incoming characters
        while (gpsSerial.available() > 0) {
            gps.encode(gpsSerial.read());
            lastGpsByteMs = millis();
        }
        gpsConnected = (lastGpsByteMs > 0 && (millis() - lastGpsByteMs) < 5000UL);

        // 2. Update IMU Gyro Yaw Integration (strictly verify I2C ACK so absent IMU never drifts)
        unsigned long nowMicros = micros();
        float dt = (nowMicros - lastImuMicros) * 1e-6f;
        lastImuMicros = nowMicros;
        if (imuConnected) {
            Wire.beginTransmission(MPU6050_I2C_ADDR);
            if (Wire.endTransmission() != 0) {
                imuConnected = false;
                yawAngle = 0.0f;
                currentYawRate = 0.0f;
            } else if (dt > 0.0f && dt < 0.2f) {
                sensors_event_t a, g, temp;
                if (mpu.getEvent(&a, &g, &temp)) {
                    float correctedRateRad = g.gyro.z - gyroZ_bias;
                    currentYawRate = correctedRateRad * 57.2957795f;
                    yawAngle += currentYawRate * dt;
                    while (yawAngle >= 360.0f) yawAngle -= 360.0f;
                    while (yawAngle < 0.0f)   yawAngle += 360.0f;
                }
            }
        } else {
            yawAngle = 0.0f;
            currentYawRate = 0.0f;
        }

        // 3. Update Analog Sensors (strictly verify wired sensors vs floating ADC noise)
        updateAnalogSensors();

        // 4. Update Lighting (Headlights & Rear Brake Lights + Hazard Failsafe)
        updateLighting(isDisconnected, isBraking);

        // 5. Thermal Throttling check
        updateThermalProtection();
    }

    void updateAnalogSensors() {
        // Battery Voltage Divider (100k/20k divider -> 3S LiPo 6V..13.5V => ADC ~1150..2800)
        int rawBat = 0, batSpread = 0;
        sampleAdcStats(PIN_BATTERY_DIVIDER, rawBat, batSpread);
        float actualVoltage = ((rawBat / 4095.0f) * 3.3f) * BATTERY_DIVIDER_RATIO;
        if (rawBat < 500 || batSpread > 260 || actualVoltage < 4.5f || actualVoltage > 20.0f) {
            batteryConnected = false;
            batteryBufferPrimed = false;
            batterySum = 0.0f;
            currentBatteryVoltage = 0.0f;
            currentBatteryPct = 0.0f;
        } else {
            batteryConnected = true;
            if (!batteryBufferPrimed) {
                batteryBufferPrimed = true;
                batterySum = 0.0f;
                for (int i = 0; i < BATTERY_SAMPLES; i++) {
                    batterySamples[i] = actualVoltage;
                    batterySum += actualVoltage;
                }
            } else {
                batterySum -= batterySamples[batterySampleIndex];
                batterySamples[batterySampleIndex] = actualVoltage;
                batterySum += actualVoltage;
                batterySampleIndex = (batterySampleIndex + 1) % BATTERY_SAMPLES;
            }
            currentBatteryVoltage = batterySum / (float)BATTERY_SAMPLES;
            float pct = ((currentBatteryVoltage - BATTERY_MIN_V) / (BATTERY_MAX_V - BATTERY_MIN_V)) * 100.0f;
            currentBatteryPct = constrain(pct, 0.0f, 100.0f);
        }

        // Turbidity Sensor (0 - 100 NTU Scale) — open floating pin reads near 0 or noisy spikes
        int rawTurb = 0, turbSpread = 0;
        sampleAdcStats(PIN_TURBIDITY, rawTurb, turbSpread);
        if (rawTurb < 180 || rawTurb > 4070 || turbSpread > 280) {
            turbidityConnected = false;
            currentTurbidity = 0.0f;
        } else {
            turbidityConnected = true;
            float turbVolt = (rawTurb / 4095.0f) * 3.3f;
            float turbScale = (3.3f - turbVolt) * (100.0f / (3.3f - 1.5f));
            currentTurbidity = constrain(turbScale, 0.0f, 100.0f);
        }

        // LDR Sensor (0 = dark, 4095 = bright)
        int rawLdr = 0, ldrSpread = 0;
        sampleAdcStats(PIN_LDR, rawLdr, ldrSpread);
        currentLdrRaw = (ldrSpread > 400 || rawLdr < 40) ? 2000 : rawLdr;

        // 10k NTC Thermistor on BTS7960 heatsink (valid divider stays ~420..3680)
        int rawNtc = 0, ntcSpread = 0;
        sampleAdcStats(PIN_NTC_THERMISTOR, rawNtc, ntcSpread);
        if (rawNtc < 420 || rawNtc > 3680 || ntcSpread > 250) {
            tempConnected = false;
            driverTempCelsius = 0.0f;
        } else {
            float vNtc = (rawNtc / 4095.0f) * 3.3f;
            float rNtc = NTC_R_BALANCE * (vNtc / (3.3f - vNtc + 1e-4f));
            float steinhart = log(rNtc / NTC_R0) / NTC_BETA + (1.0f / NTC_ROOM_TEMP_K);
            float tempC = (1.0f / steinhart) - 273.15f;
            if (tempC >= -10.0f && tempC <= 125.0f) {
                tempConnected = true;
                driverTempCelsius = tempC;
            } else {
                tempConnected = false;
                driverTempCelsius = 0.0f;
            }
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
        if (!tempConnected) {
            thermalThrottleActive = false;
            currentMaxPwm = 255;
            return;
        }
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
    bool isImuConnected() const { return imuConnected; }
    bool isGpsConnected() const { return gpsConnected; }
    bool isBatteryConnected() const { return batteryConnected; }
    bool isTempConnected() const { return tempConnected; }
    bool isTurbidityConnected() const { return turbidityConnected; }

    String getSensorErrorSummary() const {
        String errs = "";
        auto appendErr = [&](const char* e) {
            if (errs.length() > 0) errs += ",";
            errs += e;
        };
        if (!imuConnected) appendErr("No IMU");
        if (!gpsConnected) appendErr("No GPS");
        if (!batteryConnected) appendErr("No Batt");
        if (!tempConnected) appendErr("No Temp");
        if (!turbidityConnected) appendErr("No Turb");
        return errs.length() > 0 ? errs : String("NONE");
    }

    bool hasGpsFix() const { return gpsConnected && const_cast<TinyGPSPlus&>(gps).location.isValid() && const_cast<TinyGPSPlus&>(gps).location.age() < 2000; }
    double getLat() const { return hasGpsFix() ? const_cast<TinyGPSPlus&>(gps).location.lat() : 0.0; }
    double getLng() const { return hasGpsFix() ? const_cast<TinyGPSPlus&>(gps).location.lng() : 0.0; }
    float getSpeed() const { return hasGpsFix() ? (float)const_cast<TinyGPSPlus&>(gps).speed.mps() : 0.0f; } // m/s
    float getYaw() const { return imuConnected ? yawAngle : 0.0f; }
    float getYawRate() const { return imuConnected ? currentYawRate : 0.0f; }
    float getTurbidity() const { return turbidityConnected ? currentTurbidity : 0.0f; }
    float getBatteryPct() const { return batteryConnected ? currentBatteryPct : 0.0f; }
    float getBatteryV() const { return batteryConnected ? currentBatteryVoltage : 0.0f; }
    float getDriverTemp() const { return tempConnected ? driverTempCelsius : 0.0f; }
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
