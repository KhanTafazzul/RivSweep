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

class TabletLayout extends StatefulWidget {
  const TabletLayout({super.key});

  @override
  State<TabletLayout> createState() => _TabletLayoutState();
}

class _TabletLayoutState extends State<TabletLayout> with SingleTickerProviderStateMixin {
  int _selectedTab = 0;
  bool _isInspectorOpen = true;

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;

    final String batteryText = hasLive
        ? '${telemetry.batteryPct.toStringAsFixed(0)}% (${telemetry.estimatedMinutesRemaining}m)'
        : '--%';
    final String tempText = hasLive
        ? '${telemetry.driverTemp.toStringAsFixed(1)}°C'
        : '--.-°C';
    final String turbText = hasLive
        ? '${telemetry.turbidity.toStringAsFixed(1)} NTU'
        : '-- NTU';
    final String gpsText = hasLive
        ? (telemetry.gpsFix ? 'FIX' : 'NO FIX')
        : 'NO LINK';
    final String modeText = hasLive ? telemetry.mode : 'OFFLINE';

    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Bleed Map Canvas (100% Viewport)
          Positioned.fill(
            child: RiverMapView(
              rightClusterInset: _isInspectorOpen ? 356.0 : 16.0,
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Glass Safety Alert Banner
          _buildSafetyAlertBanner(boat, mission),

          // 3. Floating Top Glass Command Bar (Height 58px, 10px Inset, Pinned Non-Scrolling)
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            height: 58,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(20),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 880;
                  return Row(
                    children: [
                      // Pinned Left Section: Brand Logo + Title + Status Pills (NEVER scrolls or clips)
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.all(2),
                        child: Image.asset('assets/logo/logo_white_bg.png', fit: BoxFit.contain),
                      ),
                      const SizedBox(width: 6),
                      const Text('RivSweep GCS', style: LiquidGlassTheme.appTitle),
                      const SizedBox(width: 6),
                      _buildConnectionPill(boat),
                      if (!isCompact) ...[
                        const SizedBox(width: 4),
                        _buildMaxLimitPill(boat, mission),
                      ],

                      // Center Telemetry (Expanded with FittedBox so it never overflows)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isCompact) ...[
                                  _buildMaxLimitPill(boat, mission),
                                  const SizedBox(width: 4),
                                ],
                                LiquidGlassTelemetryCapsule(
                                  icon: Icons.battery_charging_full,
                                  label: 'BATTERY',
                                  value: batteryText,
                                  accentColor: hasLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                                ),
                                const SizedBox(width: 4),
                                LiquidGlassTelemetryCapsule(
                                  icon: Icons.thermostat,
                                  label: 'BTS7960',
                                  value: tempText,
                                  isAlert: hasLive && telemetry.driverTemp > 70.0,
                                  accentColor: hasLive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted,
                                ),
                                const SizedBox(width: 4),
                                LiquidGlassTelemetryCapsule(
                                  icon: Icons.water_drop,
                                  label: 'TURBIDITY',
                                  value: turbText,
                                  accentColor: hasLive ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted,
                                ),
                                const SizedBox(width: 4),
                                LiquidGlassTelemetryCapsule(
                                  icon: Icons.gps_fixed,
                                  label: 'GPS FIX',
                                  value: gpsText,
                                  accentColor: hasLive && telemetry.gpsFix ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                                ),
                                if (hasLive && modeText != 'OFFLINE') ...[
                                  const SizedBox(width: 4),
                                  _buildModeBadge(modeText),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Pinned Right Action Controls
                      _buildHeadlightButton(boat),
                      const SizedBox(width: 4),
                      _buildEcoButton(boat),
                      const SizedBox(width: 4),
                      DynamicRthPill(
                        isRthActive: boat.telemetry.mode == 'RTH',
                        onTap: () => boat.toggleRth(),
                        compact: true,
                      ),
                      const SizedBox(width: 4),
                      DynamicStopStartPill(
                        isStopped: boat.telemetry.mode == 'STOP',
                        isPaused: mission.missionStatus == MissionStatus.paused,
                        onTap: () => boat.toggleStopStart(
                          onResumeMission: () => mission.resumeMission(boat),
                          onPauseMission: () => mission.pauseMission(boat),
                        ),
                        compact: true,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          // 4. Floating Left Glass Navigation Rail (Width 76px, Centered Vertically)
          Positioned(
            left: 10,
            top: 78,
            bottom: 20,
            width: 76,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(22),
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  _navRailItem(0, Icons.gamepad, 'DRIVE'),
                  const SizedBox(height: 14),
                  _navRailItem(1, Icons.alt_route, 'MISSION'),
                  const SizedBox(height: 14),
                  _navRailItem(2, Icons.analytics_outlined, 'DATA'),
                  const Spacer(),

                  // Inspector Toggle Handle Button
                  LiquidGlassButton(
                    onTap: () => setState(() => _isInspectorOpen = !_isInspectorOpen),
                    borderRadius: BorderRadius.circular(14),
                    padding: const EdgeInsets.all(10),
                    tooltip: _isInspectorOpen ? 'Collapse Inspector' : 'Expand Inspector',
                    child: Icon(
                      _isInspectorOpen ? Icons.last_page : Icons.first_page,
                      color: LiquidGlassTheme.accentRiverOlive,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 5. Collapsible Floating Right Glass Inspector (Width 340px, Smooth Spring 220ms)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            top: 78,
            bottom: 16,
            right: _isInspectorOpen ? 10 : -350,
            width: 340,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: GlassControlDock(
                      selectedTab: _selectedTab,
                      onTabChanged: (idx) => setState(() => _selectedTab = idx),
                      showSegmentedHeader: true,
                      compact: true,
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: GestureDetector(
                      onTap: () => setState(() => _isInspectorOpen = false),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, size: 16, color: LiquidGlassTheme.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 6. Two-Handed Tablet Drive Overlay (Thumb-Ergonomic when DRIVE tab is active)
          if (_selectedTab == 0 && !_isInspectorOpen) ...[
            // Bottom-Left Translucent Glass Joystick (156x156dp)
            Positioned(
              left: 96,
              bottom: 24,
              child: LiquidGlassContainer(
                borderRadius: BorderRadius.circular(28),
                padding: const EdgeInsets.all(10),
                child: VirtualClaymorphicJoystick(
                  size: 156,
                  onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
                ),
              ),
            ),

            // Bottom-Right Ergonomic Action Pills
            Positioned(
              right: 16,
              bottom: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // 3-State Conveyor Pill
                  LiquidGlassContainer(
                    borderRadius: BorderRadius.circular(16),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('CONVEYOR: ', style: LiquidGlassTheme.sectionHeader),
                        GestureDetector(
                          onTap: () => boat.cycleConveyor(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              boat.telemetry.conveyor == 1
                                  ? 'FORWARD'
                                  : (boat.telemetry.conveyor == -1 ? 'REVERSE' : 'STOP'),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: LiquidGlassTheme.accentRiverOlive),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Anchor Hold
                  LiquidGlassButton(
                    onTap: () => boat.toggleAnchor(),
                    borderRadius: BorderRadius.circular(14),
                    isSelected: boat.telemetry.mode == 'ANCHOR',
                    activeColor: LiquidGlassTheme.accentAmberWarn,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.anchor, size: 16, color: LiquidGlassTheme.accentAmberWarn),
                        const SizedBox(width: 6),
                        Text(
                          boat.telemetry.mode == 'ANCHOR' ? 'ANCHORED • RELEASE' : 'ANCHOR HOLD',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _navRailItem(int index, IconData icon, String label) {
    final isSelected = _selectedTab == index && _isInspectorOpen;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() {
          _selectedTab = index;
          _isInspectorOpen = true;
        });
      },
      child: AnimatedContainer(
        duration: LiquidGlassTheme.fastMotion,
        curve: LiquidGlassTheme.springCurve,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected ? Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.2) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textSecondary,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.white : LiquidGlassTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionPill(BoatProvider boat) {
    final status = boat.connectionStatus;
    final isDemo = boat.isDemoMode;

    Color border;
    Color dotColor;
    String label;
    IconData iconData = Icons.wifi;
    bool showSpinner = false;

    if (isDemo) {
      border = const Color(0xFFBA68C8);
      dotColor = const Color(0xFFBA68C8);
      iconData = Icons.smart_toy_outlined;
      label = 'DEMO';
    } else if (status == ConnectionStatus.connected) {
      border = LiquidGlassTheme.accentRiverOlive;
      dotColor = LiquidGlassTheme.accentRiverOlive;
      label = '${boat.latencyMs}ms';
    } else if (status == ConnectionStatus.connecting) {
      border = LiquidGlassTheme.accentAmberWarn;
      dotColor = LiquidGlassTheme.accentAmberWarn;
      label = 'LINKING...';
      showSpinner = true;
    } else {
      border = LiquidGlassTheme.accentCoralDanger;
      dotColor = LiquidGlassTheme.accentCoralDanger;
      label = 'OFFLINE';
    }

    return LiquidGlassButton(
      onTap: () => ConnectionModal.show(context),
      borderColor: border,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner) ...[
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2, color: dotColor),
            ),
          ] else ...[
            Icon(iconData, size: 14, color: dotColor),
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
            ),
          ],
          const SizedBox(width: 6),
          Text(label, style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11, color: Colors.white)),
        ],
      ),
    );
  }

  Widget _buildMaxLimitPill(BoatProvider boat, MissionProvider mission) {
    final isEnabled = mission.isMaxLimitEnabled;
    final border = isEnabled ? LiquidGlassTheme.accentAmberWarn : Colors.white.withOpacity(0.18);
    final textCol = isEnabled ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted;

    return LiquidGlassButton(
      onTap: () => mission.setMaxLimitEnabled(!isEnabled, boat),
      borderColor: border,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isEnabled ? Icons.shield : Icons.shield_outlined, size: 14, color: textCol),
          const SizedBox(width: 5),
          Text(
            isEnabled ? '100m ON' : '100m OFF',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: textCol),
          ),
        ],
      ),
    );
  }

  Widget _buildModeBadge(String mode) {
    Color border = LiquidGlassTheme.textMuted;
    Color textCol = LiquidGlassTheme.textSecondary;

    switch (mode) {
      case 'OFFLINE':
        border = Colors.white.withOpacity(0.15);
        textCol = LiquidGlassTheme.textMuted;
        break;
      case 'MANUAL':
        border = LiquidGlassTheme.accentRiverOlive;
        textCol = LiquidGlassTheme.accentRiverOlive;
        break;
      case 'GOTO':
        border = LiquidGlassTheme.accentCyanNav;
        textCol = LiquidGlassTheme.accentCyanNav;
        break;
      case 'ANCHOR':
        border = LiquidGlassTheme.accentAmberWarn;
        textCol = LiquidGlassTheme.accentAmberWarn;
        break;
      case 'RTH':
        border = const Color(0xFFFF80AB);
        textCol = const Color(0xFFFF80AB);
        break;
      case 'LOITER':
        border = Colors.orangeAccent;
        textCol = Colors.orangeAccent;
        break;
      case 'STOP':
        border = LiquidGlassTheme.accentCoralDanger;
        textCol = LiquidGlassTheme.accentCoralDanger;
        break;
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: border.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 1.0),
      ),
      alignment: Alignment.center,
      child: Text(
        mode,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: textCol),
      ),
    );
  }

  Widget _buildHeadlightButton(BoatProvider boat) {
    final mode = boat.headlightMode;
    IconData icon = Icons.lightbulb_outline;
    Color col = LiquidGlassTheme.textSecondary;

    if (mode == 'ON') {
      icon = Icons.lightbulb;
      col = LiquidGlassTheme.accentAmberWarn;
    } else if (mode == 'AUTO') {
      icon = Icons.auto_awesome;
      col = LiquidGlassTheme.accentCyanNav;
    }

    return LiquidGlassButton(
      onTap: () => boat.cycleHeadlightMode(),
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: col),
          const SizedBox(width: 4),
          Text(mode, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: col)),
        ],
      ),
    );
  }

  Widget _buildEcoButton(BoatProvider boat) {
    final isEco = boat.isEcoMode;
    final col = isEco ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted;

    return LiquidGlassButton(
      onTap: () => boat.toggleEcoMode(),
      isSelected: isEco,
      activeColor: LiquidGlassTheme.accentRiverOlive,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.eco, size: 14, color: col),
          const SizedBox(width: 4),
          Text('ECO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: col)),
        ],
      ),
    );
  }

  Widget _buildSafetyAlertBanner(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;
    String? alertText;
    Color alertBg = LiquidGlassTheme.accentCoralDanger;
    IconData alertIcon = Icons.warning_rounded;

    final bool isRealGeofenceBreach = boat.hasLiveFeed &&
        mission.geofenceArmed &&
        mission.geofencePolygon.length >= 3 &&
        mission.geofenceBreached;

    if (isRealGeofenceBreach) {
      alertText = 'GEOFENCE BREACHED — AUTO-RTH TRIGGERED';
      alertBg = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.security_update_warning;
    } else if (telemetry.mode == 'LOITER') {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s)';
      alertBg = Colors.orangeAccent;
      alertIcon = Icons.signal_wifi_bad;
    } else if (telemetry.thermalThrottle) {
      alertText = 'BTS7960 THERMAL THROTTLE (>70°C)';
      alertBg = Colors.orangeAccent;
      alertIcon = Icons.thermostat;
    } else if (telemetry.jamClearing) {
      alertText = 'DEBRIS JAM DETECTED — REVERSE CLEARING';
      alertBg = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.replay;
    } else if (mission.pnrWarningActive) {
      alertText = 'POINT OF NO RETURN REACHED — RETURN HOME NOW';
      alertBg = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.battery_alert;
    }

    if (alertText == null) return const SizedBox.shrink();

    return Positioned(
      top: 74,
      left: 10,
      right: _isInspectorOpen ? 360 : 10,
      child: LiquidGlassContainer(
        borderRadius: BorderRadius.circular(14),
        backgroundColor: alertBg.withOpacity(0.85),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(alertIcon, color: Colors.white, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                alertText,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
