import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/websocket_service.dart';
import '../widgets/connection_modal.dart';
import '../widgets/glass_control_dock.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/map_view.dart';

class DesktopLayout extends StatefulWidget {
  const DesktopLayout({super.key});

  @override
  State<DesktopLayout> createState() => _DesktopLayoutState();
}

class _DesktopLayoutState extends State<DesktopLayout> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;

    // Formatting honest telemetry strings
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
        children: [
          // 1. Full-Bleed 100% Viewport Map Canvas
          Positioned.fill(
            child: RiverMapView(
              rightClusterInset: 414.0, // Safely clears 390px right dock + 12px margin
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Glass Safety Alert Banner (Below Top Command Bar)
          _buildSafetyAlertBanner(boat, mission),

          // 3. Floating Top Glass Command Bar (Inset 12px, Height 60px, Radius 20px)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            height: 60,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(20),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  // Brand Logo Badge + Title
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.5),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1)),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.all(2),
                        child: Image.asset(
                          'assets/logo/logo_white_bg.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'RivSweep GCS',
                            style: LiquidGlassTheme.appTitle,
                          ),
                          Text(
                            'AUTONOMOUS CATAMARAN',
                            style: TextStyle(
                              color: LiquidGlassTheme.textSecondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 8.5,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),

                  // Interactive WIFI / CONNECT Pill Button
                  _buildConnectionPill(boat),
                  const SizedBox(width: 8),

                  // STRICT HOME-SCREEN-ONLY 100m LIMIT TOGGLE PILL
                  _buildMaxLimitPill(boat, mission),
                  const SizedBox(width: 12),

                  // Vertical subtle divider
                  Container(width: 1, height: 26, color: Colors.white.withOpacity(0.12)),
                  const SizedBox(width: 12),

                  // Honest Live Telemetry Readout Capsules
                  LiquidGlassTelemetryCapsule(
                    icon: Icons.battery_charging_full,
                    label: 'BATTERY',
                    value: batteryText,
                    accentColor: hasLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  LiquidGlassTelemetryCapsule(
                    icon: Icons.thermostat,
                    label: 'BTS7960',
                    value: tempText,
                    isAlert: hasLive && telemetry.driverTemp > 70.0,
                    accentColor: hasLive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  LiquidGlassTelemetryCapsule(
                    icon: Icons.water_drop,
                    label: 'TURBIDITY',
                    value: turbText,
                    accentColor: hasLive ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  LiquidGlassTelemetryCapsule(
                    icon: Icons.gps_fixed,
                    label: 'GPS FIX',
                    value: gpsText,
                    accentColor: hasLive && telemetry.gpsFix ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  _buildModeBadge(modeText),

                  const Spacer(),

                  // Quick Header Action Pills
                  _buildHeadlightButton(boat),
                  const SizedBox(width: 6),
                  _buildEcoButton(boat),
                  const SizedBox(width: 6),

                  // Teal RTH Button
                  LiquidGlassButton(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      boat.returnToHome();
                    },
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.2),
                    borderColor: LiquidGlassTheme.accentCyanNav,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.home_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
                        SizedBox(width: 6),
                        Text(
                          'RTH',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: LiquidGlassTheme.accentCyanNav,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Coral-Red STOP Button
                  LiquidGlassButton(
                    onTap: () {
                      HapticFeedback.heavyImpact();
                      boat.emergencyStop();
                    },
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.25),
                    borderColor: LiquidGlassTheme.accentCoralDanger,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.stop_circle, size: 16, color: LiquidGlassTheme.accentCoralDanger),
                        SizedBox(width: 6),
                        Text(
                          'STOP',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: LiquidGlassTheme.accentCoralDanger,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 4. Floating Right Glass Control Dock (Inset 12px, Width 390px, Radius 24px)
          Positioned(
            top: 84,
            right: 12,
            bottom: 12,
            width: 390,
            child: LiquidGlassContainer(
              borderRadius: BorderRadius.circular(24),
              child: GlassControlDock(
                selectedTab: _selectedTab,
                onTabChanged: (idx) => setState(() => _selectedTab = idx),
                showSegmentedHeader: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // HELPER WIDGETS
  // ====================================================================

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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
                boxShadow: [
                  BoxShadow(color: dotColor.withOpacity(0.6), blurRadius: 4, spreadRadius: 1),
                ],
              ),
            ),
          ],
          const SizedBox(width: 7),
          Text(
            label,
            style: LiquidGlassTheme.telemetryReadout.copyWith(
              fontSize: 11.5,
              color: Colors.white,
            ),
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isEnabled ? Icons.shield : Icons.shield_outlined,
            size: 15,
            color: textCol,
          ),
          const SizedBox(width: 6),
          Text(
            isEnabled ? '100m LIMIT: ON' : '100m LIMIT: OFF',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: textCol,
              letterSpacing: 0.4,
            ),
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
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: border.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 1.0),
      ),
      alignment: Alignment.center,
      child: Text(
        mode,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: textCol,
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      tooltip: 'Headlights: $mode (Click to cycle)',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: col),
          const SizedBox(width: 5),
          Text(
            mode,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: col),
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      tooltip: isEco ? 'Eco Mode: ON (0.2 Hz telemetry)' : 'Eco Mode: OFF (1 Hz)',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.eco, size: 15, color: col),
          const SizedBox(width: 4),
          Text(
            'ECO',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: col),
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyAlertBanner(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;
    String? alertText;
    Color alertBg = LiquidGlassTheme.accentCoralDanger;
    IconData alertIcon = Icons.warning_rounded;

    if (mission.geofenceBreached) {
      alertText = 'GEOFENCE BREACHED — AUTO-RTH TRIGGERED';
      alertBg = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.security_update_warning;
    } else if (telemetry.mode == 'LOITER') {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s remaining before RTH)';
      alertBg = Colors.orangeAccent;
      alertIcon = Icons.signal_wifi_bad;
    } else if (telemetry.thermalThrottle) {
      alertText = 'BTS7960 THERMAL THROTTLE (>70°C — PWM CAPPED AT 150)';
      alertBg = Colors.orangeAccent;
      alertIcon = Icons.thermostat;
    } else if (telemetry.jamClearing) {
      alertText = 'DEBRIS JAM DETECTED — AUTO-REVERSE CLEARING ACTIVE';
      alertBg = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.replay;
    } else if (mission.pnrWarningActive) {
      alertText = 'POINT OF NO RETURN REACHED — RETURN HOME RECOMMENDED NOW';
      alertBg = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.battery_alert;
    }

    if (alertText == null) return const SizedBox.shrink();

    return Positioned(
      top: 80,
      left: 12,
      right: 414, // Doesn't overlap the right dock
      child: LiquidGlassContainer(
        borderRadius: BorderRadius.circular(16),
        backgroundColor: alertBg.withOpacity(0.85),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(alertIcon, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                alertText,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
