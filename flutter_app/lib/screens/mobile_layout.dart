import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/websocket_service.dart';
import '../widgets/connection_modal.dart';
import '../widgets/glass_control_dock.dart';
import '../widgets/joystick_pad.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/map_view.dart';

class MobileLayout extends StatefulWidget {
  const MobileLayout({super.key});

  @override
  State<MobileLayout> createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<MobileLayout> {
  int _selectedTab = 0;
  final DraggableScrollableController _sheetController = DraggableScrollableController();

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;

    final String batteryText = hasLive ? '${telemetry.batteryPct.toStringAsFixed(0)}%' : '--%';
    final String tempText = hasLive ? '${telemetry.driverTemp.toStringAsFixed(0)}°C' : '--°C';
    final String turbText = hasLive ? telemetry.turbidity.toStringAsFixed(0) : '--';
    final String gpsText = hasLive ? (telemetry.gpsFix ? 'FIX' : 'NO') : '--';
    final String modeText = hasLive ? telemetry.mode : 'OFF';

    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
      body: Stack(
        children: [
          // 1. Full-Bleed 100% Viewport Map Canvas
          const Positioned.fill(
            child: RiverMapView(
              rightClusterInset: 14.0,
              bottomClusterInset: 110.0, // Above bottom sheet collapsed level
            ),
          ),

          // 2. Sliding Glass Safety Alert Banner
          _buildSafetyAlertBanner(boat, mission, topInset),

          // 3. Floating Top Glass HUD (Two Sleek Stacked Glass Capsules)
          Positioned(
            top: topInset + 6,
            left: 10,
            right: 10,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Row 1: Brand/Wi-Fi Pill, 100m Limit Pill, RTH Pill, STOP Pill
                LiquidGlassContainer(
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    children: [
                      // White Logo Badge
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.all(2),
                        child: Image.asset('assets/logo/logo_white_bg.png', fit: BoxFit.contain),
                      ),
                      const SizedBox(width: 6),

                      // Wi-Fi Connection Pill
                      _buildConnectionPill(boat),
                      const SizedBox(width: 6),

                      // STRICT HOME-SCREEN-ONLY 100m LIMIT PILL
                      _buildMaxLimitPill(boat, mission),
                      const Spacer(),

                      // RTH
                      LiquidGlassButton(
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          boat.returnToHome();
                        },
                        borderRadius: BorderRadius.circular(10),
                        backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.2),
                        borderColor: LiquidGlassTheme.accentCyanNav,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: const Text(
                          'RTH',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentCyanNav),
                        ),
                      ),
                      const SizedBox(width: 5),

                      // STOP
                      LiquidGlassButton(
                        onTap: () {
                          HapticFeedback.heavyImpact();
                          boat.emergencyStop();
                        },
                        borderRadius: BorderRadius.circular(10),
                        backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.25),
                        borderColor: LiquidGlassTheme.accentCoralDanger,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: const Text(
                          'STOP',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: LiquidGlassTheme.accentCoralDanger),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),

                // Row 2: Compact Scrollable Glass Telemetry Strip
                LiquidGlassContainer(
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _miniChip(Icons.battery_charging_full, batteryText, hasLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted),
                        const SizedBox(width: 6),
                        _miniChip(Icons.thermostat, tempText, hasLive ? (telemetry.driverTemp > 70 ? LiquidGlassTheme.accentCoralDanger : LiquidGlassTheme.accentAmberWarn) : LiquidGlassTheme.textMuted),
                        const SizedBox(width: 6),
                        _miniChip(Icons.water_drop, '$turbText NTU', hasLive ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted),
                        const SizedBox(width: 6),
                        _miniChip(Icons.gps_fixed, 'GPS: $gpsText', hasLive && telemetry.gpsFix ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted),
                        const SizedBox(width: 6),
                        _miniBadge(modeText),
                        const SizedBox(width: 8),

                        // Lights / Eco
                        GestureDetector(
                          onTap: () => boat.cycleHeadlightMode(),
                          child: _miniChip(Icons.lightbulb_outline, boat.headlightMode, LiquidGlassTheme.textSecondary),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => boat.toggleEcoMode(),
                          child: _miniChip(Icons.eco, boat.isEcoMode ? 'ECO' : 'NORM', boat.isEcoMode ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 4. Bottom Ergonomic Thumb Controls (Above collapsed bottom sheet)
          Positioned(
            left: 14,
            bottom: 110,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(26),
              padding: const EdgeInsets.all(8),
              child: VirtualClaymorphicJoystick(
                size: 144,
                onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
              ),
            ),
          ),

          // Bottom-Right Vertical Glass Pill Stack
          Positioned(
            right: 14,
            bottom: 110,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Conveyor Cycle
                LiquidGlassButton(
                  onTap: () => boat.cycleConveyor(),
                  borderRadius: BorderRadius.circular(14),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cleaning_services_outlined, size: 14, color: LiquidGlassTheme.accentRiverOlive),
                      const SizedBox(width: 5),
                      Text(
                        boat.telemetry.conveyor == 1
                            ? 'FWD'
                            : (boat.telemetry.conveyor == -1 ? 'REV' : 'STOP'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // Anchor
                LiquidGlassButton(
                  onTap: () => boat.toggleAnchor(),
                  isSelected: boat.telemetry.mode == 'ANCHOR',
                  activeColor: LiquidGlassTheme.accentAmberWarn,
                  borderRadius: BorderRadius.circular(14),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.anchor, size: 14, color: LiquidGlassTheme.accentAmberWarn),
                      const SizedBox(width: 5),
                      Text(
                        boat.telemetry.mode == 'ANCHOR' ? 'HOLD' : 'ANCHOR',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 5. Draggable Liquid Glass Bottom Sheet (Snap points: 14%, 48%, 86%)
          DraggableScrollableSheet(
            controller: _sheetController,
            initialChildSize: 0.14,
            minChildSize: 0.14,
            maxChildSize: 0.86,
            snap: true,
            snapSizes: const [0.14, 0.48, 0.86],
            builder: (context, scrollController) {
              return LiquidGlassContainer(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Column(
                  children: [
                    // Sheet Drag Grab Handle
                    Center(
                      child: Container(
                        width: 44,
                        height: 4.5,
                        margin: const EdgeInsets.only(top: 4, bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),

                    // Apple Sliding Segmented Glass Tab Bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: LiquidGlassSegmentedBar(
                        selectedIndex: _selectedTab,
                        items: const ['DRIVE', 'MISSION', 'DATA'],
                        icons: const [Icons.gamepad, Icons.alt_route, Icons.analytics_outlined],
                        onSelect: (idx) => setState(() => _selectedTab = idx),
                        height: 44,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Tab View with >= 52dp Touch Targets
                    Expanded(
                      child: GlassControlDock(
                        selectedTab: _selectedTab,
                        onTabChanged: (idx) => setState(() => _selectedTab = idx),
                        showSegmentedHeader: false,
                        scrollController: scrollController,
                        compact: true,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionPill(BoatProvider boat) {
    final status = boat.connectionStatus;
    final isDemo = boat.isDemoMode;

    Color dotColor;
    String label;

    if (isDemo) {
      dotColor = const Color(0xFFBA68C8);
      label = 'DEMO';
    } else if (status == ConnectionStatus.connected) {
      dotColor = LiquidGlassTheme.accentRiverOlive;
      label = '${boat.latencyMs}ms';
    } else if (status == ConnectionStatus.connecting) {
      dotColor = LiquidGlassTheme.accentAmberWarn;
      label = 'LINK';
    } else {
      dotColor = LiquidGlassTheme.accentCoralDanger;
      label = 'OFF';
    }

    return LiquidGlassButton(
      onTap: () => ConnectionModal.show(context),
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 10.5, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildMaxLimitPill(BoatProvider boat, MissionProvider mission) {
    final isEnabled = mission.isMaxLimitEnabled;
    final textCol = isEnabled ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted;

    return LiquidGlassButton(
      onTap: () => mission.setMaxLimitEnabled(!isEnabled, boat),
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      borderColor: isEnabled ? LiquidGlassTheme.accentAmberWarn : Colors.white12,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isEnabled ? Icons.shield : Icons.shield_outlined, size: 12, color: textCol),
          const SizedBox(width: 4),
          Text(
            isEnabled ? '100m ON' : '100m OFF',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textCol),
          ),
        ],
      ),
    );
  }

  Widget _miniChip(IconData icon, String text, Color col) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: col),
          const SizedBox(width: 4),
          Text(
            text,
            style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 10.5, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _miniBadge(String mode) {
    Color col = LiquidGlassTheme.textSecondary;
    if (mode == 'MANUAL') col = LiquidGlassTheme.accentRiverOlive;
    if (mode == 'GOTO') col = LiquidGlassTheme.accentCyanNav;
    if (mode == 'ANCHOR') col = LiquidGlassTheme.accentAmberWarn;
    if (mode == 'RTH') col = const Color(0xFFFF80AB);
    if (mode == 'STOP') col = LiquidGlassTheme.accentCoralDanger;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: col.withOpacity(0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: col.withOpacity(0.5), width: 0.8),
      ),
      child: Text(
        mode,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: col),
      ),
    );
  }

  Widget _buildSafetyAlertBanner(BoatProvider boat, MissionProvider mission, double topInset) {
    final telemetry = boat.telemetry;
    String? alertText;
    Color alertBg = LiquidGlassTheme.accentCoralDanger;

    if (mission.geofenceBreached) {
      alertText = 'GEOFENCE BREACHED — RTH TRIGGERED';
    } else if (telemetry.mode == 'LOITER') {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s)';
      alertBg = Colors.orangeAccent;
    } else if (telemetry.thermalThrottle) {
      alertText = 'BTS7960 THERMAL THROTTLE (>70°C)';
      alertBg = Colors.orangeAccent;
    } else if (telemetry.jamClearing) {
      alertText = 'DEBRIS JAM — REVERSE CLEARING';
      alertBg = LiquidGlassTheme.accentAmberWarn;
    } else if (mission.pnrWarningActive) {
      alertText = 'POINT OF NO RETURN — RETURN HOME NOW';
    }

    if (alertText == null) return const SizedBox.shrink();

    return Positioned(
      top: topInset + 78,
      left: 10,
      right: 10,
      child: LiquidGlassContainer(
        borderRadius: BorderRadius.circular(12),
        backgroundColor: alertBg.withOpacity(0.85),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          alertText,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
        ),
      ),
    );
  }
}
