import 'package:flutter/material.dart';

import '../widgets/liquid_glass.dart';

/// Dedicated Offline Liquid Glass Operator Field Guide Page.
/// Covers ESP32 Pinout, Safety Reflexes, Failsafe Thresholds, and Keyboard Shortcuts.
class OperatorGuidePage extends StatelessWidget {
  const OperatorGuidePage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const OperatorGuidePage());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: Colors.black.withOpacity(0.16),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(26),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      // Header
                      Row(
                        children: [
                          LiquidGlassLens(
                            variant: LiquidGlassVariant.crystalOrb,
                            width: 40,
                            height: 40,
                            borderRadius: BorderRadius.circular(12),
                            accentColor: LiquidGlassTheme.accentCyanNav,
                            child: const Center(
                              child: Icon(Icons.menu_book_rounded, color: LiquidGlassTheme.accentCyanNav, size: 20),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'OPERATOR FIELD GUIDE & PINOUT',
                                  style: LiquidGlassTheme.appTitle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Offline Technical Handbook • RivSweep Autonomous Catamaran',
                                  style: LiquidGlassTheme.body,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          LiquidGlassOrb(
                            size: 38,
                            onTap: () => Navigator.of(context).pop(),
                            tooltip: 'Close Field Guide',
                            child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Expanded(
                        child: ListView(
                          physics: const BouncingScrollPhysics(),
                          children: [
                            // 1. Safety Reflexes & Watchdogs
                            _guideSection(
                              title: 'SAFETY REFLEXES & AUTONOMOUS FAILSAFES',
                              icon: Icons.shield_outlined,
                              accent: LiquidGlassTheme.accentAmberWarn,
                              items: const [
                                _GuideRow('100m Home-Screen Limit', 'Enforced strictly from the Home HUD capsule. Auto-anchors and flushes latest water route when reached.'),
                                _GuideRow('30s Breadcrumb Bridge', 'On signal loss (LOITER), boat holds station briefly then traces recorded river breadcrumbs back before switching to RTH route.'),
                                _GuideRow('15s ESP32 Auto-Rollback', 'Dual-bank OTA partitions roll back automatically if new firmware fails health heartbeat within 15 seconds.'),
                                _GuideRow('BTS7960 Thermal Throttle', 'Driver heatsink >70°C automatically caps PWM output at 150 and illuminates amber warning.'),
                                _GuideRow('Conveyor Jam Clearing', 'Sustained motor current spike triggers brief automatic reverse pulse before resuming forward sweep.'),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // 2. Desktop Keyboard Shortcuts
                            _guideSection(
                              title: 'DESKTOP KEYBOARD FLIGHT CONTROLS',
                              icon: Icons.keyboard_rounded,
                              accent: LiquidGlassTheme.accentRiverOlive,
                              items: const [
                                _GuideRow('W / Up Arrow', 'Drive Forward (Skid-Steer Differential Thrust)'),
                                _GuideRow('S / Down Arrow', 'Reverse Thrust'),
                                _GuideRow('A / D or Left / Right', 'Differential Pivot Turn Left / Right'),
                                _GuideRow('SPACEBAR', 'Immediate Emergency STOP (Zero PWM + Conveyor Halt)'),
                                _GuideRow('R Key', 'Toggle Return-to-Home (RTH)'),
                                _GuideRow('M Key', 'Cycle 4-Way Map Tile Style (Dark / Classic / Daylight / Satellite)'),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // 3. ESP32 Hardware Pinout Reference
                            _guideSection(
                              title: 'ESP32 CONTROLLER HARDWARE PINOUT',
                              icon: Icons.memory_rounded,
                              accent: LiquidGlassTheme.accentCyanNav,
                              items: const [
                                _GuideRow('Port / Stbd BTS7960 Drivers', 'Dual differential H-bridge PWM channels with hardware thermal sensing'),
                                _GuideRow('Conveyor Belt Driver', 'Bidirectional 0.85m front debris scoop (Reverse / Stop / Forward)'),
                                _GuideRow('GPS Module (UART)', 'NMEA 9600/115200 baud 3D fix feed for Lawnmower & RTH guidance'),
                                _GuideRow('IMU + Magnetometer (I2C)', 'Yaw heading fusion & current drift vector estimation during Anchor Hold'),
                                _GuideRow('Turbidity & Battery ADC', 'Analog water clarity (NTU) + 3S LiPo voltage divider monitoring'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _guideSection({
    required String title,
    required IconData icon,
    required Color accent,
    required List<_GuideRow> items,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      accentColor: accent.withOpacity(0.45),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: LiquidGlassTheme.sectionHeader.copyWith(color: accent),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...items.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.title,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    row.detail,
                    style: LiquidGlassTheme.body.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideRow {
  final String title;
  final String detail;
  const _GuideRow(this.title, this.detail);
}
