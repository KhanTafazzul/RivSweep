#ifndef CONFIG_H
#define CONFIG_H

#include <Arduino.h>

// Firmware Version
#define FIRMWARE_VERSION      "1.0.0"

// ====================================================================
// PHYSICAL BOAT PIN DEFINITIONS
// ====================================================================

// Left Motor BTS7960 Motor Driver
#define PIN_LEFT_RPWM         32
#define PIN_LEFT_LPWM         33

// Right Motor BTS7960 Motor Driver
#define PIN_RIGHT_RPWM        25
#define PIN_RIGHT_LPWM        26

// Front Conveyor Belt Motor Driver
#define PIN_CONVEYOR_FWD      27
#define PIN_CONVEYOR_REV      14

// GPS NEO-6M (HardwareSerial 1)
#define PIN_GPS_RX            16
#define PIN_GPS_TX            17
#define GPS_BAUDRATE          9600

// IMU MPU-6050 (I2C)
#define PIN_I2C_SDA           21
#define PIN_I2C_SCL           22
#define MPU6050_I2C_ADDR      0x68

// Analog Environmental & Health Sensors
#define PIN_TURBIDITY         34
#define PIN_BATTERY_DIVIDER   35
#define PIN_LDR               36
#define PIN_NTC_THERMISTOR    39

// Auto-Headlights (White LEDs) & Rear Brake Lights (Red LEDs)
#define PIN_HEADLIGHTS        4
#define PIN_BRAKELIGHTS       2

// ====================================================================
// PWM TIMERS & MOTOR SPECS (ESP32 LEDC)
// ====================================================================
#define PWM_FREQ              20000 // 20 kHz ultrasonic for silent motor operation
#define PWM_RESOLUTION        8     // 8-bit (0 - 255)

#define CH_LEFT_RPWM          0
#define CH_LEFT_LPWM          1
#define CH_RIGHT_RPWM         2
#define CH_RIGHT_LPWM         3
#define CH_CONVEYOR_FWD       4
#define CH_CONVEYOR_REV       5

// ====================================================================
// NETWORK & WEBSOCKET SETTINGS
// ====================================================================
#define AP_SSID               "RiverBoat_Network"
#define AP_PASS               "rivercleaner"
#define AP_CHANNEL            1
#define AP_MAX_CONN           4
#define WS_PORT               81

// ====================================================================
// SECURITY & ENCRYPTION CONTRACT
// ====================================================================
// 32-Byte Pre-Shared Key (AES-256)
#define AES_PRE_SHARED_KEY    "RiverBoatMasterSecretKey2025!#*"
#define DEFAULT_ENABLE_CRYPTO true

// ====================================================================
// HARDWARE SENSOR CONSTANTS
// ====================================================================
// Battery Voltage Divider: 100k / 20k resistor divider -> Ratio = (100+20)/20 = 6.0
// 12.6V max input -> 2.1V at ADC pin
#define BATTERY_DIVIDER_RATIO 6.0f
#define BATTERY_MIN_V         10.5f // 3S LiPo empty cut-off (3.5V per cell)
#define BATTERY_MAX_V         12.6f // 3S LiPo full charge (4.2V per cell)
#define BATTERY_RTH_THRESHOLD 15.0f // Trigger Auto-RTH when <= 15%

// NTC Thermistor: 10k at 25C, B-constant = 3950
#define NTC_R_BALANCE         10000.0f
#define NTC_BETA              3950.0f
#define NTC_ROOM_TEMP_K       298.15f
#define NTC_R0                10000.0f
#define TEMP_THROTTLE_CELSIUS 70.0f
#define TEMP_RESTORE_CELSIUS  65.0f

// LDR Headlights Hysteresis (ADC 12-bit: 0 - 4095)
#define LDR_DARK_THRESHOLD    1200  // Turn ON when darker than this
#define LDR_LIGHT_THRESHOLD   2000  // Turn OFF when brighter than this

// Conveyor Dimensions & Cleaning Metrics
#define BOAT_PONTOON_SPACING  0.65f // Meters
#define BOAT_CONVEYOR_WIDTH   0.85f // Meters
#define WAYPOINT_ARRIVE_DIST  1.5f  // Meters
#define ANCHOR_DRIFT_DIST     3.0f  // Meters

// Heartbeat & Failsafe Timings
#define HEARTBEAT_TIMEOUT_MS  5000  // Enter LOITER if no ping for 5s
#define LOITER_DURATION_MS    30000 // Escalate to RTH after 30s LOITER
#define TELEMETRY_NORMAL_MS   1000  // 1 Hz
#define TELEMETRY_ECO_MS      5000  // 0.2 Hz

// ====================================================================
// DEFAULT BOAT IDENTITY & OWNER PROFILE (OVERWRITTEN VIA PROVISIONING NVS)
// ====================================================================
#define DEFAULT_BOAT_NAME     "RivSweep-01"
#define DEFAULT_OWNER_NAME    "RivSweep Operator"
#define DEFAULT_OWNER_MOBILE  "Add on flash"
#define DEFAULT_OWNER_WA      "Add on flash"
#define DEFAULT_OWNER_IG      "@rivsweep"
#define DEFAULT_OWNER_EMAIL   "support@rivsweep.local"

// ====================================================================
// OPTIONAL ON-BOARD TOUCH DISPLAY SPI / I2C PINOUT (4" & 7")
// ====================================================================
#define TFT_SPI_SCK           18
#define TFT_SPI_MOSI          23
#define TFT_SPI_MISO          19
#define TFT_PIN_CS            15
#define TFT_PIN_DC            5
#define TFT_PIN_RST           -1
#define TFT_TOUCH_CS          13

#endif // CONFIG_H
