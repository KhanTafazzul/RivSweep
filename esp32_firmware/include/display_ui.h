#ifndef DISPLAY_UI_H
#define DISPLAY_UI_H

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)

#include <Arduino.h>
#include <Wire.h>
#include <LovyanGFX.hpp>
#if defined(CONFIG_IDF_TARGET_ESP32S3)
  #include <lgfx/v1/platforms/esp32s3/Panel_RGB.hpp>
  #include <lgfx/v1/platforms/esp32s3/Bus_RGB.hpp>
  #include <lgfx/v1/platforms/esp32/Light_CH422G.hpp>
#endif
#include "config.h"

struct DisplaySnapshot {
    String boatName;
    String ssid;
    String pass;
    String mode;
    String rthStage;
    String fwVer;
    int rthSeq;
    int wsClients;
    bool softApOk;
    bool imuOk;
    bool gpsOk;
    bool battOk;
    bool tempOk;
    bool turbOk;
    String sensorErr;
    bool gpsFix;
    double lat;
    double lng;
    double distHomeM;
    float speedMps;
    float yawDeg;
    float turbidityNtu;
    float batteryPct;
    float batteryV;
    float driverTempC;
    bool thermalThrottle;
    bool headlightsOn;
    int conveyorState;
    bool limitEnabled;
    bool limitTriggered;
    String ownerName;
    String ownerMobile;
    String ownerWhatsapp;
    String ownerInstagram;
    String ownerEmail;
};

#if defined(DISPLAY_4INCH)
class LGFX_RivSweep : public lgfx::LGFX_Device {
    lgfx::Panel_Device* _activePanel = nullptr;
    String _driverName = "spi_st7796";

    static bool probeI2c(int sda, int scl, uint8_t addr) {
        if (sda < 0 || scl < 0) return false;
        TwoWire w(1);
        if (!w.begin(sda, scl, 100000)) return false;
        w.beginTransmission(addr);
        bool ok = (w.endTransmission() == 0);
        w.end();
        return ok;
    }

    void setupSpiSt7796() {
        _driverName = "spi_st7796";
        auto* bus = new lgfx::Bus_SPI();
        auto* panel = new lgfx::Panel_ST7796();
        auto* light = new lgfx::Light_PWM();
        auto* touch = new lgfx::Touch_XPT2046();

        {
            auto cfg = bus->config();
            cfg.spi_host = TFT_SPI_HOST;
            cfg.spi_mode = 0;
            cfg.freq_write = 40000000;
            cfg.freq_read = 16000000;
            cfg.spi_3wire = false;
            cfg.use_lock = true;
            cfg.dma_channel = SPI_DMA_CH_AUTO;
            cfg.pin_sclk = TFT_SPI_SCK;
            cfg.pin_mosi = TFT_SPI_MOSI;
            cfg.pin_miso = TFT_SPI_MISO;
            cfg.pin_dc = TFT_PIN_DC;
            bus->config(cfg);
            panel->setBus(bus);
        }
        {
            auto cfg = panel->config();
            cfg.pin_cs = TFT_PIN_CS;
            cfg.pin_rst = TFT_PIN_RST;
            cfg.pin_busy = -1;
            cfg.panel_width = 320;
            cfg.panel_height = 480;
            cfg.memory_width = 320;
            cfg.memory_height = 480;
            cfg.invert = false;
            cfg.rgb_order = false;
            cfg.bus_shared = true;
            panel->config(cfg);
        }
        {
            auto cfg = light->config();
            cfg.pin_bl = TFT_PIN_BL;
            cfg.invert = false;
            cfg.freq = 12000;
            cfg.pwm_channel = 7;
            light->config(cfg);
            panel->setLight(light);
        }
        {
            auto cfg = touch->config();
            cfg.x_min = 300;
            cfg.x_max = 3900;
            cfg.y_min = 200;
            cfg.y_max = 3900;
            cfg.pin_int = -1;
            cfg.bus_shared = true;
            cfg.offset_rotation = 0;
            cfg.spi_host = TFT_SPI_HOST;
            cfg.freq = 2500000;
            cfg.pin_sclk = TFT_SPI_SCK;
            cfg.pin_mosi = TFT_SPI_MOSI;
            cfg.pin_miso = TFT_SPI_MISO;
            cfg.pin_cs = TFT_TOUCH_CS;
            touch->config(cfg);
            panel->setTouch(touch);
        }
        _activePanel = panel;
        setPanel(_activePanel);
    }

#if defined(CONFIG_IDF_TARGET_ESP32S3)
    void setupGuition4848S040() {
        _driverName = "guition_4848s040";
        auto* bus = new lgfx::Bus_RGB();
        auto* panel = new lgfx::Panel_ST7701_guition_esp32_4848S040();
        auto* light = new lgfx::Light_PWM();
        auto* touch = new lgfx::Touch_GT911();

        {
            auto cfg = panel->config();
            cfg.memory_width = 480;
            cfg.memory_height = 480;
            cfg.panel_width = 480;
            cfg.panel_height = 480;
            cfg.offset_x = 0;
            cfg.offset_y = 0;
            panel->config(cfg);
        }
        {
            auto cfg = panel->config_detail();
            cfg.pin_cs = 39;
            cfg.pin_sclk = 48;
            cfg.pin_mosi = 47;
            cfg.use_psram = 1;
            panel->config_detail(cfg);
        }
        {
            auto cfg = bus->config();
            cfg.panel = panel;
            cfg.pin_d0 = GPIO_NUM_4;
            cfg.pin_d1 = GPIO_NUM_5;
            cfg.pin_d2 = GPIO_NUM_6;
            cfg.pin_d3 = GPIO_NUM_7;
            cfg.pin_d4 = GPIO_NUM_15;
            cfg.pin_d5 = GPIO_NUM_8;
            cfg.pin_d6 = GPIO_NUM_20;
            cfg.pin_d7 = GPIO_NUM_3;
            cfg.pin_d8 = GPIO_NUM_46;
            cfg.pin_d9 = GPIO_NUM_9;
            cfg.pin_d10 = GPIO_NUM_10;
            cfg.pin_d11 = GPIO_NUM_11;
            cfg.pin_d12 = GPIO_NUM_12;
            cfg.pin_d13 = GPIO_NUM_13;
            cfg.pin_d14 = GPIO_NUM_14;
            cfg.pin_d15 = GPIO_NUM_0;
            cfg.pin_henable = GPIO_NUM_18;
            cfg.pin_vsync = GPIO_NUM_17;
            cfg.pin_hsync = GPIO_NUM_16;
            cfg.pin_pclk = GPIO_NUM_21;
            cfg.freq_write = 14000000;
            cfg.hsync_polarity = 0;
            cfg.hsync_front_porch = 10;
            cfg.hsync_pulse_width = 8;
            cfg.hsync_back_porch = 50;
            cfg.vsync_polarity = 0;
            cfg.vsync_front_porch = 10;
            cfg.vsync_pulse_width = 8;
            cfg.vsync_back_porch = 20;
            bus->config(cfg);
            panel->setBus(bus);
        }
        {
            auto cfg = light->config();
            cfg.pin_bl = GPIO_NUM_38;
            cfg.invert = false;
            cfg.freq = 12000;
            cfg.pwm_channel = 7;
            light->config(cfg);
            panel->setLight(light);
        }
        {
            auto cfg = touch->config();
            cfg.x_min = 0;
            cfg.x_max = 479;
            cfg.y_min = 0;
            cfg.y_max = 479;
            cfg.pin_int = -1;
            cfg.pin_rst = -1;
            cfg.pin_sda = GPIO_NUM_19;
            cfg.pin_scl = GPIO_NUM_45;
            cfg.i2c_port = 1;
            cfg.i2c_addr = 0x5D;
            cfg.freq = 400000;
            touch->config(cfg);
            panel->setTouch(touch);
        }
        _activePanel = panel;
        setPanel(_activePanel);
    }

    void setupMakerfabs4Inch() {
        _driverName = "makerfabs_4inch";
        auto* bus = new lgfx::Bus_RGB();
        auto* panel = new lgfx::Panel_ST7701();
        auto* light = new lgfx::Light_PWM();
        auto* touch = new lgfx::Touch_GT911();

        {
            auto cfg = panel->config();
            cfg.memory_width = 480;
            cfg.memory_height = 480;
            cfg.panel_width = 480;
            cfg.panel_height = 480;
            panel->config(cfg);
        }
        {
            auto cfg = panel->config_detail();
            cfg.pin_cs = 1;
            cfg.pin_sclk = 12;
            cfg.pin_mosi = 11;
            cfg.use_psram = 1;
            panel->config_detail(cfg);
        }
        {
            auto cfg = bus->config();
            cfg.panel = panel;
            cfg.pin_d0 = GPIO_NUM_6;
            cfg.pin_d1 = GPIO_NUM_7;
            cfg.pin_d2 = GPIO_NUM_15;
            cfg.pin_d3 = GPIO_NUM_16;
            cfg.pin_d4 = GPIO_NUM_8;
            cfg.pin_d5 = GPIO_NUM_0;
            cfg.pin_d6 = GPIO_NUM_9;
            cfg.pin_d7 = GPIO_NUM_14;
            cfg.pin_d8 = GPIO_NUM_47;
            cfg.pin_d9 = GPIO_NUM_48;
            cfg.pin_d10 = GPIO_NUM_3;
            cfg.pin_d11 = GPIO_NUM_39;
            cfg.pin_d12 = GPIO_NUM_40;
            cfg.pin_d13 = GPIO_NUM_41;
            cfg.pin_d14 = GPIO_NUM_42;
            cfg.pin_d15 = GPIO_NUM_2;
            cfg.pin_henable = GPIO_NUM_45;
            cfg.pin_vsync = GPIO_NUM_4;
            cfg.pin_hsync = GPIO_NUM_5;
            cfg.pin_pclk = GPIO_NUM_21;
            cfg.freq_write = 14000000;
            cfg.hsync_polarity = 0;
            cfg.hsync_front_porch = 10;
            cfg.hsync_pulse_width = 8;
            cfg.hsync_back_porch = 50;
            cfg.vsync_polarity = 0;
            cfg.vsync_front_porch = 10;
            cfg.vsync_pulse_width = 8;
            cfg.vsync_back_porch = 20;
            cfg.pclk_idle_high = 0;
            cfg.de_idle_high = 1;
            bus->config(cfg);
            panel->setBus(bus);
        }
        {
            auto cfg = light->config();
            cfg.pin_bl = GPIO_NUM_44;
            cfg.invert = false;
            cfg.freq = 12000;
            cfg.pwm_channel = 7;
            light->config(cfg);
            panel->setLight(light);
        }
        {
            auto cfg = touch->config();
            cfg.x_min = 0;
            cfg.x_max = 479;
            cfg.y_min = 0;
            cfg.y_max = 479;
            cfg.bus_shared = false;
            cfg.i2c_port = 1;
            cfg.pin_int = GPIO_NUM_NC;
            cfg.pin_sda = GPIO_NUM_17;
            cfg.pin_scl = GPIO_NUM_18;
            cfg.pin_rst = GPIO_NUM_38;
            cfg.freq = 400000;
            touch->config(cfg);
            panel->setTouch(touch);
        }
        _activePanel = panel;
        setPanel(_activePanel);
    }

    void setupWaveshareRgb() {
        _driverName = "waveshare_43_rgb";
        auto* bus = new lgfx::Bus_RGB();
        auto* panel = new lgfx::Panel_RGB();
        auto* light = new lgfx::Light_CH422G();
        auto* touch = new lgfx::Touch_GT911();

        {
            auto cfg = panel->config();
            cfg.memory_width = 800;
            cfg.memory_height = 480;
            cfg.panel_width = 800;
            cfg.panel_height = 480;
            panel->config(cfg);
        }
        {
            auto cfg = panel->config_detail();
            cfg.use_psram = 1;
            panel->config_detail(cfg);
        }
        {
            auto cfg = bus->config();
            cfg.panel = panel;
            cfg.pin_d0 = GPIO_NUM_14;
            cfg.pin_d1 = GPIO_NUM_38;
            cfg.pin_d2 = GPIO_NUM_18;
            cfg.pin_d3 = GPIO_NUM_17;
            cfg.pin_d4 = GPIO_NUM_10;
            cfg.pin_d5 = GPIO_NUM_39;
            cfg.pin_d6 = GPIO_NUM_0;
            cfg.pin_d7 = GPIO_NUM_45;
            cfg.pin_d8 = GPIO_NUM_48;
            cfg.pin_d9 = GPIO_NUM_47;
            cfg.pin_d10 = GPIO_NUM_21;
            cfg.pin_d11 = GPIO_NUM_1;
            cfg.pin_d12 = GPIO_NUM_2;
            cfg.pin_d13 = GPIO_NUM_42;
            cfg.pin_d14 = GPIO_NUM_41;
            cfg.pin_d15 = GPIO_NUM_40;
            cfg.pin_henable = GPIO_NUM_5;
            cfg.pin_vsync = GPIO_NUM_3;
            cfg.pin_hsync = GPIO_NUM_46;
            cfg.pin_pclk = GPIO_NUM_7;
            cfg.freq_write = 16000000;
            cfg.hsync_polarity = 0;
            cfg.hsync_front_porch = 8;
            cfg.hsync_pulse_width = 4;
            cfg.hsync_back_porch = 8;
            cfg.vsync_polarity = 0;
            cfg.vsync_front_porch = 16;
            cfg.vsync_pulse_width = 4;
            cfg.vsync_back_porch = 16;
            cfg.pclk_idle_high = 1;
            bus->config(cfg);
            panel->setBus(bus);
        }
        {
            auto cfg = light->config();
            cfg.pin_sda = GPIO_NUM_8;
            cfg.pin_scl = GPIO_NUM_9;
            cfg.i2c_port = 0;
            cfg.freq = 400000;
            cfg.pin_bl = 2;
            cfg.shadow_init = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4);
            light->config(cfg);
            panel->setLight(light);
        }
        {
            auto cfg = touch->config();
            cfg.x_min = 0;
            cfg.y_min = 0;
            cfg.x_max = 800;
            cfg.y_max = 480;
            cfg.bus_shared = false;
            cfg.i2c_port = 0;
            cfg.i2c_addr = 0x5D;
            cfg.pin_sda = GPIO_NUM_8;
            cfg.pin_scl = GPIO_NUM_9;
            cfg.pin_int = GPIO_NUM_4;
            cfg.pin_rst = -1;
            cfg.freq = 400000;
            touch->config(cfg);
            panel->setTouch(touch);
        }
        _activePanel = panel;
        setPanel(_activePanel);
    }

    void setupWt32Sc01Plus() {
        _driverName = "wt32_sc01_plus";
        auto* bus = new lgfx::Bus_Parallel8();
        auto* panel = new lgfx::Panel_ST7796();
        auto* light = new lgfx::Light_PWM();
        auto* touch = new lgfx::Touch_FT5x06();

        {
            auto cfg = bus->config();
            cfg.freq_write = 40000000;
            cfg.pin_wr = 47;
            cfg.pin_rd = -1;
            cfg.pin_rs = 0;
            cfg.pin_d0 = 9;
            cfg.pin_d1 = 46;
            cfg.pin_d2 = 3;
            cfg.pin_d3 = 8;
            cfg.pin_d4 = 18;
            cfg.pin_d5 = 17;
            cfg.pin_d6 = 16;
            cfg.pin_d7 = 15;
            bus->config(cfg);
            panel->setBus(bus);
        }
        {
            auto cfg = panel->config();
            cfg.pin_cs = -1;
            cfg.pin_rst = 4;
            cfg.pin_busy = -1;
            cfg.panel_width = 320;
            cfg.panel_height = 480;
            cfg.invert = true;
            cfg.bus_shared = false;
            panel->config(cfg);
        }
        {
            auto cfg = light->config();
            cfg.pin_bl = 45;
            cfg.invert = false;
            cfg.freq = 44100;
            cfg.pwm_channel = 7;
            light->config(cfg);
            panel->setLight(light);
        }
        {
            auto cfg = touch->config();
            cfg.x_min = 0;
            cfg.x_max = 320;
            cfg.y_min = 0;
            cfg.y_max = 480;
            cfg.pin_int = 7;
            cfg.pin_rst = -1;
            cfg.bus_shared = true;
            cfg.i2c_port = 1;
            cfg.i2c_addr = 0x38;
            cfg.pin_sda = 6;
            cfg.pin_scl = 5;
            cfg.freq = 400000;
            touch->config(cfg);
            panel->setTouch(touch);
        }
        _activePanel = panel;
        setPanel(_activePanel);
    }
#endif

public:
    const String& driverName() const { return _driverName; }

    void configureProfile(const String& profile) {
        if (_activePanel != nullptr) return;
#if defined(CONFIG_IDF_TARGET_ESP32S3)
        if (profile == "guition_4848s040") { setupGuition4848S040(); return; }
        if (profile == "makerfabs_4inch") { setupMakerfabs4Inch(); return; }
        if (profile == "waveshare_43_rgb") { setupWaveshareRgb(); return; }
        if (profile == "wt32_sc01_plus") { setupWt32Sc01Plus(); return; }
        if (profile == "spi_st7796") { setupSpiSt7796(); return; }

        // Automatic hardware probe via I2C touch/expander + PSRAM signature
        const bool hasPsram = (ESP.getPsramSize() > 0);
        if (hasPsram && (probeI2c(19, 45, 0x5D) || probeI2c(19, 45, 0x14))) {
            setupGuition4848S040();
        } else if (hasPsram && (probeI2c(17, 18, 0x5D) || probeI2c(17, 18, 0x14))) {
            setupMakerfabs4Inch();
        } else if (hasPsram && probeI2c(8, 9, 0x24)) {
            setupWaveshareRgb();
        } else if (probeI2c(6, 5, 0x38)) {
            setupWt32Sc01Plus();
        } else {
            setupSpiSt7796();
        }
#else
        setupSpiSt7796();
#endif
    }
};
#else
// DISPLAY_7INCH (800x480 SPI RA8875 + GT911 Capacitive Touch)
class LGFX_RivSweep : public lgfx::LGFX_Device {
    lgfx::Panel_RA8875 _panel;
    lgfx::Bus_SPI _bus;
    lgfx::Touch_GT911 _touch;
    String _driverName = "ra8875_7inch";
public:
    const String& driverName() const { return _driverName; }
    void configureProfile(const String&) {}
    LGFX_RivSweep() {
        {
            auto cfg = _bus.config();
            cfg.spi_host = TFT_SPI_HOST;
            cfg.spi_mode = 0;
            cfg.freq_write = 20000000;
            cfg.freq_read = 10000000;
            cfg.use_lock = true;
            cfg.dma_channel = SPI_DMA_CH_AUTO;
            cfg.pin_sclk = TFT_SPI_SCK;
            cfg.pin_mosi = TFT_SPI_MOSI;
            cfg.pin_miso = TFT_SPI_MISO;
            cfg.pin_dc = TFT_PIN_DC;
            _bus.config(cfg);
            _panel.setBus(&_bus);
        }
        {
            auto cfg = _panel.config();
            cfg.pin_cs = TFT_PIN_CS;
            cfg.pin_rst = TFT_PIN_RST;
            cfg.pin_busy = -1;
            cfg.panel_width = 800;
            cfg.panel_height = 480;
            cfg.memory_width = 800;
            cfg.memory_height = 480;
            cfg.bus_shared = true;
            _panel.config(cfg);
        }
        {
            auto cfg = _touch.config();
            cfg.x_min = 0;
            cfg.x_max = 800;
            cfg.y_min = 0;
            cfg.y_max = 480;
            cfg.pin_int = -1;
            cfg.pin_rst = -1;
            cfg.bus_shared = false;
            cfg.i2c_port = 0;
            cfg.i2c_addr = 0x5D;
            cfg.pin_sda = PIN_I2C_SDA;
            cfg.pin_scl = PIN_I2C_SCL;
            cfg.freq = 400000;
            _touch.config(cfg);
            _panel.setTouch(&_touch);
        }
        setPanel(&_panel);
    }
};
#endif

typedef void (*TouchActionCallback)(const char* action);

class BoatDisplayUI {
private:
    LGFX_RivSweep lcd;
    bool showAboutPage = false;
    bool needsFullRedraw = true;
    unsigned long lastRenderMs = 0;

    // Double-click anywhere gesture state
    bool wasTouchDown = false;
    unsigned long lastTapReleaseMs = 0;
    unsigned long tapWindowStartMs = 0;
    int globalTapCount = 0;

    // Palette (Midnight River + Cyan/Olive/Amber/Coral Glass Accents)
    static constexpr uint32_t COL_BG       = 0x060B12;
    static constexpr uint32_t COL_CARD     = 0x101C2A;
    static constexpr uint32_t COL_BORDER   = 0x2B425B;
    static constexpr uint32_t COL_CYAN     = 0x38BDF8;
    static constexpr uint32_t COL_GREEN    = 0x30D158;
    static constexpr uint32_t COL_AMBER    = 0xFF9F0A;
    static constexpr uint32_t COL_RED      = 0xFF453A;
    static constexpr uint32_t COL_TEXT     = 0xF8FAFC;
    static constexpr uint32_t COL_MUTED    = 0x94A3B8;

    int W() const { return lcd.width(); }
    int H() const { return lcd.height(); }

    uint32_t modeColor(const String& m) {
        if (m == "STOP") return COL_RED;
        if (m == "RTH" || m == "GOTO") return COL_CYAN;
        if (m == "ANCHOR" || m == "LOITER") return COL_AMBER;
        return COL_GREEN;
    }

    void drawCard(int x, int y, int w, int h, uint32_t borderCol = COL_BORDER, uint32_t fillCol = COL_CARD) {
        lcd.fillRoundRect(x, y, w, h, 10, fillCol);
        lcd.drawRoundRect(x, y, w, h, 10, borderCol);
    }

    void drawMetricTile(int x, int y, int w, int h, const char* label, const String& value, uint32_t accent) {
        drawCard(x, y, w, h, COL_BORDER);
        lcd.setTextColor(COL_MUTED, COL_CARD);
        lcd.setTextSize(W() >= 700 ? 1.4f : 1.0f);
        lcd.setCursor(x + 10, y + 8);
        lcd.print(label);

        lcd.setTextColor(accent, COL_CARD);
        lcd.setTextSize(W() >= 700 ? 2.4f : 1.8f);
        lcd.setCursor(x + 10, y + (W() >= 700 ? 32 : 24));
        lcd.print(value);
    }

    void drawDashboard(const DisplaySnapshot& s) {
        const bool is7 = (W() >= 700);
        const int pad = is7 ? 14 : 8;
        const int hdrH = is7 ? 56 : 42;
        const int btnH = is7 ? 56 : 42;
        const int bodyTop = pad + hdrH + 8;
        const int bodyBottom = H() - pad - btnH - 8;
        const int bodyH = bodyBottom - bodyTop;

        if (needsFullRedraw) {
            lcd.fillScreen(COL_BG);
        }

        // 1. Header Capsule (Triple-Tap Here -> Opens Owner About Page)
        drawCard(pad, pad, W() - pad * 2, hdrH, COL_CYAN);
        lcd.setTextColor(COL_TEXT, COL_CARD);
        lcd.setTextSize(is7 ? 2.1f : 1.5f);
        lcd.setCursor(pad + 12, pad + (is7 ? 10 : 6));
        lcd.print(s.boatName);

        lcd.setTextColor(COL_MUTED, COL_CARD);
        lcd.setTextSize(is7 ? 1.15f : 0.90f);
        lcd.setCursor(pad + 12, pad + (is7 ? 34 : 24));
        if (!s.softApOk) {
            lcd.setTextColor(COL_RED, COL_CARD);
            lcd.printf("ERR: AP FAILED | 2x Tap: Contact");
        } else {
            lcd.printf("AP:%s (%d GCS) | %s | 2x Tap: Contact",
                s.ssid.c_str(), s.wsClients,
                s.wsClients > 0 ? "LINK OK" : "WAIT GCS");
        }

        // Mode Badge on Top Right
        int badgeW = is7 ? 132 : 94;
        int badgeX = W() - pad - badgeW - 8;
        uint32_t mCol = modeColor(s.mode);
        drawCard(badgeX, pad + 6, badgeW, hdrH - 12, mCol, 0x0A1520);
        lcd.setTextColor(mCol, 0x0A1520);
        lcd.setTextSize(is7 ? 1.9f : 1.4f);
        lcd.setTextDatum(MC_DATUM);
        lcd.drawString(s.mode, badgeX + badgeW / 2, pad + hdrH / 2);
        lcd.setTextDatum(TL_DATUM);

        // 2. Telemetry Grid (3 columns x 3 rows showing EVERY real sensor + error state)
        int gap = is7 ? 10 : 6;
        int colW = (W() - pad * 2 - gap * 2) / 3;
        int rowH = (bodyH - gap * 2) / 3;

        // Row 1
        drawMetricTile(pad, bodyTop, colW, rowH, "BATTERY",
            s.battOk ? (String(s.batteryPct, 0) + "% " + String(s.batteryV, 1) + "V") : String("NO SENSOR"),
            !s.battOk ? COL_RED : (s.batteryPct < 20.0f ? COL_RED : COL_GREEN));

        String gpsTitleVal = !s.gpsOk ? String("NO GPS") : (s.gpsFix ? ("FIX " + String(s.distHomeM, 0) + "m") : String("NO FIX"));
        drawMetricTile(pad + colW + gap, bodyTop, colW, rowH, "GPS & HOME",
            gpsTitleVal,
            !s.gpsOk ? COL_RED : (s.gpsFix ? COL_CYAN : COL_AMBER));

        String yawText = s.imuOk ? (String(s.yawDeg, 0) + "d") : String("NO IMU");
        String spdText = s.gpsOk ? (String(s.speedMps, 1) + "m/s") : String("--");
        drawMetricTile(pad + (colW + gap) * 2, bodyTop, colW, rowH, "SPEED / YAW",
            spdText + " " + yawText,
            s.imuOk ? COL_TEXT : COL_AMBER);

        // Row 2
        int r2y = bodyTop + rowH + gap;
        drawMetricTile(pad, r2y, colW, rowH, "TURBIDITY",
            s.turbOk ? (String(s.turbidityNtu, 1) + " NTU") : String("NO SENSOR"),
            s.turbOk ? COL_CYAN : COL_RED);

        drawMetricTile(pad + colW + gap, r2y, colW, rowH, "DRIVER TEMP",
            !s.tempOk ? String("NO SENSOR") : (String(s.driverTempC, 1) + (s.thermalThrottle ? "C THROT" : "C OK")),
            !s.tempOk ? COL_RED : (s.thermalThrottle ? COL_RED : (s.driverTempC > 55.0f ? COL_AMBER : COL_GREEN)));

        String convStr = (s.conveyorState == 1) ? "FWD" : (s.conveyorState == -1 ? "REV" : "STOP");
        drawMetricTile(pad + (colW + gap) * 2, r2y, colW, rowH, "CONVEYOR / LIGHTS",
            convStr + " | " + (s.headlightsOn ? "ON" : "OFF"),
            s.conveyorState != 0 ? COL_GREEN : COL_MUTED);

        // Row 3
        int r3y = r2y + rowH + gap;
        drawMetricTile(pad, r3y, colW, rowH, "COORDINATES",
            !s.gpsOk ? String("NO GPS") : (s.gpsFix ? (String(s.lat, 4) + "," + String(s.lng, 4)) : String("Waiting Fix")),
            !s.gpsOk ? COL_RED : (s.gpsFix ? COL_TEXT : COL_AMBER));

        drawMetricTile(pad + colW + gap, r3y, colW, rowH, "LINK / ERRORS",
            s.sensorErr != "NONE" ? s.sensorErr : (s.wsClients > 0 ? String("GCS CONNECTED") : String("ALL SENSORS OK")),
            s.sensorErr != "NONE" ? COL_AMBER : COL_GREEN);

        drawMetricTile(pad + (colW + gap) * 2, r3y, colW, rowH, "100m SAFETY",
            s.limitTriggered ? "LIMIT HIT" : (s.limitEnabled ? "ARMED 100m" : "BYPASSED"),
            s.limitTriggered ? COL_RED : (s.limitEnabled ? COL_AMBER : COL_MUTED));

        // 3. Bottom Touch Control Bar (STOP | RTH | ANCHOR | CONVEYOR)
        int btnY = H() - pad - btnH;
        int btnW = (W() - pad * 2 - gap * 3) / 4;
        drawActionButton(pad, btnY, btnW, btnH, "STOP", COL_RED, s.mode == "STOP");
        drawActionButton(pad + (btnW + gap), btnY, btnW, btnH, "RTH", COL_CYAN, s.mode == "RTH");
        drawActionButton(pad + (btnW + gap) * 2, btnY, btnW, btnH, "ANCHOR", COL_AMBER, s.mode == "ANCHOR");
        drawActionButton(pad + (btnW + gap) * 3, btnY, btnW, btnH, "CONVEYOR", COL_GREEN, s.conveyorState != 0);

        needsFullRedraw = false;
    }

    void drawActionButton(int x, int y, int w, int h, const char* label, uint32_t col, bool active) {
        uint32_t fill = active ? 0x162C3D : COL_CARD;
        drawCard(x, y, w, h, col, fill);
        lcd.setTextColor(col, fill);
        lcd.setTextSize(W() >= 700 ? 1.8f : 1.3f);
        lcd.setTextDatum(MC_DATUM);
        lcd.drawString(label, x + w / 2, y + h / 2);
        lcd.setTextDatum(TL_DATUM);
    }

    void drawAboutPage(const DisplaySnapshot& s) {
        const bool is7 = (W() >= 700);
        const int pad = is7 ? 20 : 12;

        if (needsFullRedraw) {
            lcd.fillScreen(COL_BG);
        }

        drawCard(pad, pad, W() - pad * 2, H() - pad * 2, COL_CYAN, COL_CARD);

        lcd.setTextColor(COL_CYAN, COL_CARD);
        lcd.setTextSize(is7 ? 2.4f : 1.7f);
        lcd.setCursor(pad + 18, pad + 16);
        lcd.print("ABOUT & OWNER CONTACT");

        lcd.setTextColor(COL_MUTED, COL_CARD);
        lcd.setTextSize(is7 ? 1.3f : 1.0f);
        lcd.setCursor(pad + 18, pad + (is7 ? 46 : 36));
        lcd.printf("%s  |  SoftAP: %s  |  FW v%s", s.boatName.c_str(), s.ssid.c_str(), s.fwVer.c_str());

        int y = pad + (is7 ? 84 : 62);
        int rowStep = is7 ? 56 : 36;
        drawAboutRow(pad + 18, y, "Owner:", s.ownerName, COL_TEXT, is7);       y += rowStep;
        drawAboutRow(pad + 18, y, "Mobile:", s.ownerMobile, COL_GREEN, is7);    y += rowStep;
        drawAboutRow(pad + 18, y, "WhatsApp:", s.ownerWhatsapp, COL_GREEN, is7); y += rowStep;
        drawAboutRow(pad + 18, y, "Instagram:", s.ownerInstagram, COL_CYAN, is7); y += rowStep;
        drawAboutRow(pad + 18, y, "Email:", s.ownerEmail, COL_AMBER, is7);

        int backW = is7 ? 260 : 200;
        int backH = is7 ? 52 : 38;
        int backX = (W() - backW) / 2;
        int backY = H() - pad - backH - 14;
        drawActionButton(backX, backY, backW, backH, "BACK TO DASHBOARD", COL_CYAN, true);

        needsFullRedraw = false;
    }

    void drawAboutRow(int x, int y, const char* key, const String& val, uint32_t valCol, bool is7) {
        lcd.setTextColor(COL_MUTED, COL_CARD);
        lcd.setTextSize(is7 ? 1.8f : 1.3f);
        lcd.setCursor(x, y);
        lcd.print(key);

        lcd.setTextColor(valCol, COL_CARD);
        lcd.setCursor(x + (is7 ? 150 : 96), y);
        lcd.print(val);
    }

public:
    void begin(const String& requestedProfile = "auto") {
        lcd.configureProfile(requestedProfile);
        lcd.init();
        if (lcd.width() < lcd.height()) {
            lcd.setRotation(1);
        } else {
            lcd.setRotation(0);
        }
        lcd.setBrightness(240);
        lcd.fillScreen(COL_BG);
        needsFullRedraw = true;
        Serial.printf("[DISPLAY] Initialized driver=%s (%dx%d)\n",
                      lcd.driverName().c_str(), lcd.width(), lcd.height());
    }

    const String& getActiveDriverName() const { return lcd.driverName(); }

    void invalidate() {
        needsFullRedraw = true;
    }

    void update(const DisplaySnapshot& s, TouchActionCallback onAction) {
        uint16_t tx = 0, ty = 0;
        bool down = lcd.getTouch(&tx, &ty);
        unsigned long now = millis();

        if (!down && wasTouchDown && (now - lastTapReleaseMs > 40)) {
            lastTapReleaseMs = now;
            const bool is7 = (W() >= 700);
            const int pad = is7 ? 14 : 8;
            const int hdrH = is7 ? 56 : 42;

            if (showAboutPage) {
                int backY = H() - (is7 ? 86 : 64);
                // Tap BACK button or double-tap anywhere to close contact details
                if ((int)ty >= backY) {
                    globalTapCount = 0;
                    showAboutPage = false;
                    needsFullRedraw = true;
                } else {
                    if (globalTapCount == 0 || (now - tapWindowStartMs > 650)) {
                        tapWindowStartMs = now;
                        globalTapCount = 1;
                    } else {
                        globalTapCount++;
                    }
                    if (globalTapCount >= 2) {
                        globalTapCount = 0;
                        showAboutPage = false;
                        needsFullRedraw = true;
                    }
                }
            } else {
                int btnH = is7 ? 56 : 42;
                int btnY = H() - pad - btnH;
                if ((int)ty >= btnY && onAction) {
                    globalTapCount = 0;
                    int gap = is7 ? 10 : 6;
                    int btnW = (W() - pad * 2 - gap * 3) / 4;
                    if ((int)tx < pad + btnW + gap / 2) onAction("STOP");
                    else if ((int)tx < pad + (btnW + gap) * 2 - gap / 2) onAction("RTH");
                    else if ((int)tx < pad + (btnW + gap) * 3 - gap / 2) onAction("ANCHOR");
                    else onAction("CONVEYOR");
                    needsFullRedraw = true;
                } else {
                    // Double-tap anywhere on the dashboard -> Show Owner Contact Details
                    if (globalTapCount == 0 || (now - tapWindowStartMs > 650)) {
                        tapWindowStartMs = now;
                        globalTapCount = 1;
                    } else {
                        globalTapCount++;
                    }
                    if (globalTapCount >= 2) {
                        globalTapCount = 0;
                        showAboutPage = true;
                        needsFullRedraw = true;
                    }
                }
            }
        }
        wasTouchDown = down;

        if (needsFullRedraw || (now - lastRenderMs >= 900)) {
            lastRenderMs = now;
            if (showAboutPage) {
                drawAboutPage(s);
            } else {
                drawDashboard(s);
            }
        }
    }
};

#endif // DISPLAY_4INCH || DISPLAY_7INCH
#endif // DISPLAY_UI_H
