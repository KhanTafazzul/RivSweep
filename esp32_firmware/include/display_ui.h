#ifndef DISPLAY_UI_H
#define DISPLAY_UI_H

#if defined(DISPLAY_4INCH) || defined(DISPLAY_7INCH)

#include <Arduino.h>
#include <LovyanGFX.hpp>
#include "config.h"

struct DisplaySnapshot {
    String boatName;
    String ssid;
    String mode;
    String rthStage;
    String fwVer;
    int rthSeq;
    int wsClients;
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
    lgfx::Panel_ST7796 _panel;
    lgfx::Bus_SPI _bus;
    lgfx::Touch_XPT2046 _touch;
public:
    LGFX_RivSweep() {
        {
            auto cfg = _bus.config();
            cfg.spi_host = VSPI_HOST;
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
            _bus.config(cfg);
            _panel.setBus(&_bus);
        }
        {
            auto cfg = _panel.config();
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
            _panel.config(cfg);
        }
        {
            auto cfg = _touch.config();
            cfg.x_min = 300;
            cfg.x_max = 3900;
            cfg.y_min = 200;
            cfg.y_max = 3900;
            cfg.pin_int = -1;
            cfg.bus_shared = true;
            cfg.offset_rotation = 0;
            cfg.spi_host = VSPI_HOST;
            cfg.freq = 2500000;
            cfg.pin_sclk = TFT_SPI_SCK;
            cfg.pin_mosi = TFT_SPI_MOSI;
            cfg.pin_miso = TFT_SPI_MISO;
            cfg.pin_cs = TFT_TOUCH_CS;
            _touch.config(cfg);
            _panel.setTouch(&_touch);
        }
        setPanel(&_panel);
    }
};
#else
// DISPLAY_7INCH (800x480 SPI RA8875 + GT911 Capacitive Touch)
class LGFX_RivSweep : public lgfx::LGFX_Device {
    lgfx::Panel_RA8875 _panel;
    lgfx::Bus_SPI _bus;
    lgfx::Touch_GT911 _touch;
public:
    LGFX_RivSweep() {
        {
            auto cfg = _bus.config();
            cfg.spi_host = VSPI_HOST;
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

    // Triple-click gesture state on top header
    bool wasTouchDown = false;
    unsigned long lastTapReleaseMs = 0;
    unsigned long tapWindowStartMs = 0;
    int headerTapCount = 0;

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
        lcd.setTextSize(is7 ? 1.2f : 0.95f);
        lcd.setCursor(pad + 12, pad + (is7 ? 34 : 24));
        lcd.printf("AP: %s (%d) | FW v%s | 3x Tap for About", s.ssid.c_str(), s.wsClients, s.fwVer.c_str());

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

        // 2. Telemetry Grid (3 columns x 3 rows showing EVERY subsystem)
        int gap = is7 ? 10 : 6;
        int colW = (W() - pad * 2 - gap * 2) / 3;
        int rowH = (bodyH - gap * 2) / 3;

        // Row 1
        drawMetricTile(pad, bodyTop, colW, rowH, "BATTERY",
            String(s.batteryPct, 0) + "% (" + String(s.batteryV, 1) + "V)",
            s.batteryPct < 20.0f ? COL_RED : COL_GREEN);

        drawMetricTile(pad + colW + gap, bodyTop, colW, rowH, "GPS & HOME",
            String(s.gpsFix ? "FIX " : "WAIT ") + String(s.distHomeM, 0) + "m",
            s.gpsFix ? COL_CYAN : COL_AMBER);

        drawMetricTile(pad + (colW + gap) * 2, bodyTop, colW, rowH, "SPEED / YAW",
            String(s.speedMps, 1) + "m/s " + String(s.yawDeg, 0) + "d",
            COL_TEXT);

        // Row 2
        int r2y = bodyTop + rowH + gap;
        drawMetricTile(pad, r2y, colW, rowH, "TURBIDITY",
            String(s.turbidityNtu, 1) + " NTU",
            COL_CYAN);

        drawMetricTile(pad + colW + gap, r2y, colW, rowH, "DRIVER TEMP",
            String(s.driverTempC, 1) + (s.thermalThrottle ? "C THROT" : "C OK"),
            s.thermalThrottle ? COL_RED : (s.driverTempC > 55.0f ? COL_AMBER : COL_GREEN));

        String convStr = (s.conveyorState == 1) ? "FWD" : (s.conveyorState == -1 ? "REV" : "STOP");
        drawMetricTile(pad + (colW + gap) * 2, r2y, colW, rowH, "CONVEYOR / LIGHTS",
            convStr + " | " + (s.headlightsOn ? "ON" : "OFF"),
            s.conveyorState != 0 ? COL_GREEN : COL_MUTED);

        // Row 3
        int r3y = r2y + rowH + gap;
        drawMetricTile(pad, r3y, colW, rowH, "COORDINATES",
            s.gpsFix ? (String(s.lat, 4) + "," + String(s.lng, 4)) : "Waiting GPS",
            COL_TEXT);

        drawMetricTile(pad + colW + gap, r3y, colW, rowH, "RTH SYNC",
            "#" + String(s.rthSeq) + " " + s.rthStage,
            COL_CYAN);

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
    void begin() {
        lcd.init();
        lcd.setRotation(1);
        lcd.fillScreen(COL_BG);
        needsFullRedraw = true;
    }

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
                if ((int)ty >= backY) {
                    showAboutPage = false;
                    needsFullRedraw = true;
                }
            } else {
                // Triple-click detection on header/status strip
                if ((int)ty <= pad + hdrH + 14) {
                    if (headerTapCount == 0 || (now - tapWindowStartMs > 1200)) {
                        tapWindowStartMs = now;
                        headerTapCount = 1;
                    } else {
                        headerTapCount++;
                    }
                    if (headerTapCount >= 3) {
                        headerTapCount = 0;
                        showAboutPage = true;
                        needsFullRedraw = true;
                    }
                } else {
                    int btnH = is7 ? 56 : 42;
                    int btnY = H() - pad - btnH;
                    if ((int)ty >= btnY && onAction) {
                        int gap = is7 ? 10 : 6;
                        int btnW = (W() - pad * 2 - gap * 3) / 4;
                        if ((int)tx < pad + btnW + gap / 2) onAction("STOP");
                        else if ((int)tx < pad + (btnW + gap) * 2 - gap / 2) onAction("RTH");
                        else if ((int)tx < pad + (btnW + gap) * 3 - gap / 2) onAction("ANCHOR");
                        else onAction("CONVEYOR");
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
