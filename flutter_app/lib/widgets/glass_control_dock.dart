import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../screens/esp_firmware_center_page.dart';
import '../screens/operator_guide_page.dart';
import '../screens/rth_route_test_page.dart';
import '../services/app_self_update_service.dart';
import '../services/database_service.dart';
import '../services/device_location_service.dart';
import 'app_update_dialog.dart';
import 'joystick_pad.dart';
import 'liquid_glass.dart';

/// Domain-separated 4-Tab Water-Droplet Apple Liquid Glass Control Dock:
/// Tab 0: DRIVE (Manual Piloting & Deck Hardware)
/// Tab 1: MISSION (Autonomous Routing, Geofence & Map Layers)
/// Tab 2: LOGS (Pre-Launch Readiness, Live Telemetry, CSV Vault & Field Guide)
/// Tab 3: FIRMWARE (Opens dedicated EspFirmwareCenterPage)
class GlassControlDock extends StatefulWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final bool showSegmentedHeader;
  final ScrollController? scrollController;
  final bool compact;

  const GlassControlDock({
    super.key,
    required this.selectedTab,
    required this.onTabChanged,
    this.showSegmentedHeader = true,
    this.scrollController,
    this.compact = false,
  });

  @override
  State<GlassControlDock> createState() => _GlassControlDockState();
}

class _GlassControlDockState extends State<GlassControlDock> {
  int _dbCount = 0;
  List<Map<String, String>> _actionLogs = const [];
  bool _setupExpanded = true;
  bool _safetyExpanded = true;
  bool _zonesExpanded = true;
  bool _overlaysExpanded = false;

  @override
  void initState() {
    super.initState();
    _refreshDbCount();
  }

  Future<void> _refreshDbCount() async {
    final count = await DatabaseService.instance.getTelemetryCount();
    final actions = await DatabaseService.instance.getOperatorActionLogs(limit: 12);
    if (mounted) {
      setState(() {
        _dbCount = count;
        _actionLogs = actions;
      });
    }
  }

  void _handleTabTap(int idx) {
    // Part C1: FIRMWARE renders inline inside the panel stack just like DRIVE/MISSION/LOGS.
    widget.onTabChanged(idx);
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final safeTab = widget.selectedTab.clamp(0, 3);

    return Column(
      children: [
        if (widget.showSegmentedHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: LiquidGlassSegmentedControl(
              selectedIndex: safeTab,
              items: const ['DRIVE', 'MISSION', 'LOGS', 'FIRMWARE'],
              icons: const [
                Icons.gamepad_outlined,
                Icons.alt_route_rounded,
                Icons.analytics_outlined,
                Icons.memory_rounded,
              ],
              onSelect: _handleTabTap,
              height: widget.compact ? 40 : 44,
            ),
          ),
        ],
        Expanded(
          child: AnimatedSwitcher(
            duration: LiquidGlassTheme.regularMotion,
            switchInCurve: LiquidGlassTheme.springCurve,
            switchOutCurve: Curves.easeIn,
            child: KeyedSubtree(
              key: ValueKey<int>(safeTab),
              child: _buildSelectedTab(safeTab, boat, mission),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedTab(int index, BoatProvider boat, MissionProvider mission) {
    switch (index) {
      case 0:
        return _buildDriveTab(boat, mission);
      case 1:
        return _buildMissionTab(boat, mission);
      case 2:
        return _buildLogsTab(boat, mission);
      case 3:
      default:
        return _buildFirmwareLauncherTab(boat);
    }
  }

  // ====================================================================
  // TAB 1: DRIVE (Fail-safe Gated Manual Piloting & Hardware — Part A)
  // ====================================================================
  Widget _buildDriveTab(BoatProvider boat, MissionProvider mission) {
    final isAnchorActive = boat.telemetry.mode == 'ANCHOR';
    final conveyorState = boat.telemetry.conveyor;
    final int conveyorIdx = conveyorState == -1 ? 0 : (conveyorState == 0 ? 1 : 2);
    final int headlightIdx = boat.headlightMode == 'AUTO' ? 0 : (boat.headlightMode == 'ON' ? 1 : 2);
    final bool liveControls = boat.areDriveControlsEnabled;
    final String disabledReason = boat.controlDisabledReason ?? 'Not connected';
    final bool armedAndLive = liveControls && boat.isArmed;
    final headingSol = boat.evaluateHeadingForBearing(0.0);

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        6,
        widget.compact ? 10 : 12,
        14,
      ),
      children: [
        // Live Boat Compass & ARM/DISARM Side-by-Side Row (Parts A2, D3, D4, D9)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left Card: Boat Compass & Speed
              Expanded(
                flex: 11,
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                  borderRadius: BorderRadius.circular(16),
                  accentColor: (boat.hasLiveFeed && headingSol.isAvailable)
                      ? headingSol.stickColor
                      : LiquidGlassTheme.textMuted,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        height: 34,
                        child: CustomPaint(
                          painter: _DriveCompassDialPainter(
                            headingDeg: headingSol.trueHeadingDeg,
                            needleColor: (boat.hasLiveFeed && headingSol.isAvailable)
                                ? headingSol.stickColor
                                : LiquidGlassTheme.textMuted,
                            isLive: boat.hasLiveFeed && headingSol.isAvailable,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    'COMPASS',
                                    style: LiquidGlassTheme.sectionHeader,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: ((boat.hasLiveFeed && headingSol.isAvailable)
                                            ? headingSol.stickColor
                                            : LiquidGlassTheme.textMuted)
                                        .withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    boat.hasLiveFeed ? headingSol.activeSource : 'OFFLINE',
                                    style: TextStyle(
                                      color: (boat.hasLiveFeed && headingSol.isAvailable)
                                          ? headingSol.stickColor
                                          : LiquidGlassTheme.textMuted,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              boat.hasLiveFeed ? headingSol.cardinalText : 'No data',
                              style: LiquidGlassTheme.telemetryReadout.copyWith(
                                fontSize: 12.5,
                                color: (boat.hasLiveFeed && headingSol.isAvailable)
                                    ? Colors.white
                                    : LiquidGlassTheme.textMuted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              boat.hasLiveFeed
                                  ? (boat.telemetry.gpsOk
                                      ? '${boat.telemetry.speed.toStringAsFixed(2)} m/s'
                                      : 'No GPS')
                                  : 'No data',
                              style: LiquidGlassTheme.telemetryReadout.copyWith(
                                fontSize: 10.5,
                                color: (boat.hasLiveFeed && boat.telemetry.gpsOk)
                                    ? LiquidGlassTheme.accentCyanNav
                                    : LiquidGlassTheme.textMuted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Right Card: Compact Propulsion ARM / DISARM Gate (Parts A1, A2, A3)
              Expanded(
                flex: 10,
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                  borderRadius: BorderRadius.circular(16),
                  accentColor: !liveControls
                      ? LiquidGlassTheme.accentCoralDanger
                      : (armedAndLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentAmberWarn),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            armedAndLive ? Icons.verified_user_rounded : Icons.lock_outline_rounded,
                            size: 13,
                            color: armedAndLive
                                ? LiquidGlassTheme.accentRiverOlive
                                : (liveControls ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCoralDanger),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              armedAndLive ? 'ARMED' : 'DISARMED',
                              style: TextStyle(
                                color: armedAndLive
                                    ? LiquidGlassTheme.accentRiverOlive
                                    : (liveControls ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCoralDanger),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LiquidGlassButton(
                        height: 31,
                        borderRadius: BorderRadius.circular(10),
                        isDisabled: !liveControls,
                        borderColor: armedAndLive
                            ? LiquidGlassTheme.accentCoralDanger
                            : LiquidGlassTheme.accentRiverOlive,
                        backgroundColor: (armedAndLive
                                ? LiquidGlassTheme.accentCoralDanger
                                : LiquidGlassTheme.accentRiverOlive)
                            .withOpacity(0.22),
                        tooltip: !liveControls
                            ? disabledReason
                            : (armedAndLive
                                ? 'Disarm motors immediately'
                                : 'Arm motors (auto-disarms after 60s idle or link loss)'),
                        onTap: !liveControls
                            ? null
                            : () {
                                if (armedAndLive) {
                                  boat.disarm(reason: 'Operator disarmed');
                                } else {
                                  boat.arm();
                                }
                                _refreshDbCount();
                              },
                        child: Text(
                          armedAndLive ? 'DISARM' : 'ARM MOTORS',
                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (boat.deadmanWarning != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: LiquidGlassTheme.accentCoralDanger.withOpacity(0.22),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: LiquidGlassTheme.accentCoralDanger),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 14, color: LiquidGlassTheme.accentCoralDanger),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    boat.deadmanWarning!,
                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),

        // GROUP 1: Propulsion & Steering
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'PROPULSION & STEERING',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!liveControls) ...[
                    const SizedBox(width: 6),
                    Text(
                      disabledReason,
                      style: const TextStyle(
                        color: LiquidGlassTheme.accentCoralDanger,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: LiquidGlassJoystick(
                  size: 136,
                  isDisabled: !armedAndLive,
                  disabledReason: !liveControls ? disabledReason : 'Tap ARM MOTORS',
                  onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
                ),
              ),
              const SizedBox(height: 8),

              // Live Motor PWM Bars
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'MOTOR PWM OUTPUT',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    liveControls ? 'L: ${boat.leftMotorPwm} | R: ${boat.rightMotorPwm}' : 'No data',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: liveControls ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _buildPwmBar('L', liveControls ? boat.leftMotorPwm : 0),
              const SizedBox(height: 5),
              _buildPwmBar('R', liveControls ? boat.rightMotorPwm : 0),
              const SizedBox(height: 8),

              // Max Speed Limiter Slider (Part A1, G1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      liveControls ? 'MAX SPEED LIMITER' : 'MAX SPEED LIMITER ($disabledReason)',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${(boat.speedLimit * 100).round()}%',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: liveControls ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
              LiquidGlassSlider(
                value: boat.speedLimit,
                min: 0.40,
                max: 1.00,
                divisions: 6,
                isDisabled: !liveControls,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: liveControls ? (val) => boat.setSpeedLimit(val) : null,
              ),
              const SizedBox(height: 6),

              // Motor Trim Balance Slider + Reset (Part A1, G1)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      liveControls ? 'MOTOR TRIM BALANCE' : 'MOTOR TRIM ($disabledReason)',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    boat.trimBalance > 0
                        ? '+${(boat.trimBalance * 100).round()}% R'
                        : (boat.trimBalance < 0
                            ? '${(boat.trimBalance * 100).round()}% L'
                            : 'CENTER'),
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: liveControls ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    isDisabled: !liveControls,
                    tooltip: liveControls ? 'Reset motor trim to center' : disabledReason,
                    onTap: liveControls ? () => boat.resetTrim() : null,
                    borderRadius: BorderRadius.circular(8),
                    borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: const Text(
                      'RESET',
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentRiverOlive),
                    ),
                  ),
                ],
              ),
              LiquidGlassSlider(
                value: boat.trimBalance,
                min: -0.20,
                max: 0.20,
                divisions: 20,
                isDisabled: !liveControls,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: liveControls ? (val) => boat.setTrimBalance(val) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // GROUP 2: Cleaning & Deck Hardware (Parts A1, A6, E2, G1)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'CONVEYOR • Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
                    tooltip: 'Adjust RivSweep collection width',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.straighten, size: 11, color: LiquidGlassTheme.accentRiverOlive),
                        SizedBox(width: 4),
                        Text('WIDTH', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentRiverOlive)),
                      ],
                    ),
                  ),
                ],
              ),
              if (!liveControls) ...[
                const SizedBox(height: 4),
                Text(disabledReason, style: const TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontSize: 10)),
              ],
              const SizedBox(height: 8),
              LiquidGlassSegmentedControl(
                selectedIndex: conveyorIdx,
                items: const ['REVERSE', 'Stop conveyor', 'FORWARD'],
                icons: const [Icons.fast_rewind_rounded, Icons.stop_circle_outlined, Icons.play_arrow_rounded],
                height: 40,
                isDisabled: !liveControls,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onSelect: (idx) {
                  if (!liveControls) return;
                  boat.sendConveyor(idx == 0 ? -1 : (idx == 1 ? 0 : 1));
                  _refreshDbCount();
                },
              ),
              const SizedBox(height: 8),

              const Text('HEADLIGHTS', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 6),
              LiquidGlassSegmentedControl(
                selectedIndex: headlightIdx,
                items: const ['AUTO', 'ON', 'OFF'],
                icons: const [Icons.auto_awesome, Icons.lightbulb_rounded, Icons.lightbulb_outline],
                height: 36,
                isDisabled: !liveControls,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onSelect: (idx) {
                  if (!liveControls) return;
                  boat.setHeadlights(['AUTO', 'ON', 'OFF'][idx]);
                },
              ),
              const SizedBox(height: 6),

              LiquidGlassSwitchRow(
                leadingIcon: Icons.eco_outlined,
                title: 'Eco Mode',
                subtitle: liveControls
                    ? 'Low-rate telemetry to extend battery'
                    : disabledReason,
                value: boat.isEcoMode,
                isDisabled: !liveControls,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: liveControls ? (_) => boat.toggleEcoMode() : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // GROUP 3: Station Keeping & Home (Parts A1, A5)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'STATION KEEPING & HOME',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!liveControls) ...[
                    const SizedBox(width: 6),
                    Text(
                      disabledReason,
                      style: const TextStyle(
                        color: LiquidGlassTheme.accentCoralDanger,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: isAnchorActive
                        ? LiquidGlassHoldButton(
                            height: 44,
                            borderRadius: BorderRadius.circular(12),
                            accentColor: LiquidGlassTheme.accentAmberWarn,
                            isDisabled: !liveControls,
                            tooltip: liveControls ? 'Hold 1.5s to release anchor' : disabledReason,
                            onConfirmed: liveControls
                                ? () {
                                    boat.toggleAnchor();
                                    _refreshDbCount();
                                  }
                                : null,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.anchor, size: 15, color: LiquidGlassTheme.accentAmberWarn),
                                SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'HOLD: RELEASE ANCHOR',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : LiquidGlassButton(
                            height: 44,
                            borderRadius: BorderRadius.circular(12),
                            isDisabled: !liveControls,
                            activeColor: LiquidGlassTheme.accentRiverOlive,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tooltip: liveControls ? 'Hold position at current coordinates' : disabledReason,
                            onTap: liveControls
                                ? () {
                                    boat.toggleAnchor();
                                    _refreshDbCount();
                                  }
                                : null,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.anchor_outlined, size: 16, color: Colors.white),
                                SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'ANCHOR HOLD',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LiquidGlassButton(
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
                      isDisabled: !liveControls,
                      tooltip: liveControls ? 'Set Home dock to RivSweep position' : disabledReason,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onTap: liveControls
                          ? () {
                              final current = LatLng(boat.telemetry.lat, boat.telemetry.lng);
                              boat.setHome(current);
                              _refreshDbCount();
                              LiquidGlassToast.show(
                                context,
                                'Home dock set to RivSweep coordinates.',
                                icon: Icons.home_work_rounded,
                                accentColor: LiquidGlassTheme.accentRiverOlive,
                              );
                            }
                          : null,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.home_work_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'SET HOME BOAT',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiquidGlassButton(
                width: double.infinity,
                height: 42,
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.45),
                isDisabled: !liveControls,
                tooltip: liveControls ? 'Set Home dock to tablet/laptop GPS' : disabledReason,
                onTap: liveControls
                    ? () {
                        final op = DeviceLocationService.instance.currentCoord;
                        if (op != null) {
                          boat.setHome(op);
                          _refreshDbCount();
                          LiquidGlassToast.show(
                            context,
                            'Home dock updated to your device GPS.',
                            icon: Icons.person_pin_circle_rounded,
                            accentColor: LiquidGlassTheme.accentRiverOlive,
                          );
                        } else {
                          LiquidGlassToast.show(
                            context,
                            'Device GPS not yet locked. Waiting for location fix...',
                            icon: Icons.gps_not_fixed_rounded,
                            accentColor: LiquidGlassTheme.accentAmberWarn,
                          );
                        }
                      }
                    : null,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.person_pin_circle_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'SET HOME AT MY DEVICE (GPS)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPwmBar(String side, int pwm) {
    final double norm = (pwm.abs() / 255.0).clamp(0.0, 1.0);
    final Color barColor =
        pwm >= 0 ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger;

    return Row(
      children: [
        SizedBox(
          width: 14,
          child: Text(side, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: LiquidGlassTheme.textSecondary)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: LiquidGlassProgressBar(value: norm, height: 6.5, activeColor: barColor),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 32,
          child: Text(
            '$pwm',
            textAlign: TextAlign.right,
            style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 10.5),
          ),
        ),
      ],
    );
  }

  // ====================================================================
  // TAB 2: MISSION (4 Collapsible Sections: Setup, Safety, Zones, Overlays — Part G4)
  // ====================================================================
  Widget _buildMissionTab(BoatProvider boat, MissionProvider mission) {
    final bool isTapActive = mission.interactionMode == MapInteractionMode.tapToNavigate;
    final bool isGridDrawing = mission.interactionMode == MapInteractionMode.drawGridPolygon;
    final bool isGeofenceDrawing = mission.interactionMode == MapInteractionMode.drawGeofencePolygon;
    final bool canLaunch = mission.canLaunchSweep(boat);
    final String? routeTestReason = boat.routeTestDisabledReason;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        8,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // 1. Collapsible SETUP Section
        _collapsibleSection(
          title: 'SETUP',
          icon: Icons.tune_rounded,
          expanded: _setupExpanded,
          onToggle: () => setState(() => _setupExpanded = !_setupExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: 'Autonomous deterministic waypoint steering',
                child: LiquidGlassSwitchRow(
                  leadingIcon: Icons.touch_app_outlined,
                  title: 'Tap-to-Navigate',
                  subtitle: 'Tap the river map to set a target',
                  value: isTapActive,
                  isDisabled: !boat.areDriveControlsEnabled,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                  onChanged: boat.areDriveControlsEnabled
                      ? (val) => mission.setInteractionMode(
                            val ? MapInteractionMode.tapToNavigate : MapInteractionMode.none,
                          )
                      : null,
                ),
              ),
              if (mission.tapWaypoint != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 15, color: LiquidGlassTheme.accentCyanNav),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'TARGET: ${mission.tapWaypoint!.latitude.toStringAsFixed(5)}, ${mission.tapWaypoint!.longitude.toStringAsFixed(5)}',
                          style: LiquidGlassTheme.telemetryReadout.copyWith(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                LiquidGlassButton(
                  width: double.infinity,
                  height: 40,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentCoralDanger,
                  onTap: () => mission.clearTapWaypoint(),
                  child: const Center(
                    child: Text(
                      'CANCEL WAYPOINT',
                      style: TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.cleaning_services_outlined, color: LiquidGlassTheme.accentRiverOlive, size: 16),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text('COVERAGE PATTERN', style: LiquidGlassTheme.cardTitle, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
                    tooltip: 'Set collection swath width (Width ${mission.boatWidthMeters.toStringAsFixed(2)} m)',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                          style: LiquidGlassTheme.sectionHeader.copyWith(fontSize: 9.5, color: LiquidGlassTheme.accentRiverOlive),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.edit, size: 10, color: LiquidGlassTheme.accentRiverOlive),
                      ],
                    ),
                  ),
                ],
              ),
              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 10),
                LiquidGlassProgressBar(
                  value: (mission.currentWaypointIndex / mission.lawnmowerWaypoints.length).clamp(0.0, 1.0),
                  height: 6,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('WP ${mission.currentWaypointIndex + 1} / ${mission.lawnmowerWaypoints.length}', style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11)),
                    Text(
                      mission.missionStatus == MissionStatus.running
                          ? 'RUNNING'
                          : (mission.missionStatus == MissionStatus.paused ? 'PAUSED' : 'READY'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: mission.missionStatus == MissionStatus.running
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.accentAmberWarn,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (mission.missionStatus == MissionStatus.idle || mission.missionStatus == MissionStatus.completed)
                  LiquidGlassButton(
                    width: double.infinity,
                    height: 44,
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
                    borderColor: LiquidGlassTheme.accentRiverOlive,
                    isDisabled: !canLaunch,
                    tooltip: canLaunch ? 'Launch automated coverage pattern' : boat.preLaunchSummaryText,
                    onTap: canLaunch
                        ? () {
                            HapticFeedback.mediumImpact();
                            mission.startMission(boat);
                            _refreshDbCount();
                          }
                        : null,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.play_arrow_rounded, color: canLaunch ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            canLaunch ? 'START COVERAGE' : 'LAUNCH BLOCKED (${boat.failingPreLaunchChecks.length} CHECKS)',
                            style: TextStyle(
                              color: canLaunch ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          height: 44,
                          borderRadius: BorderRadius.circular(12),
                          borderColor: mission.missionStatus == MissionStatus.running
                              ? LiquidGlassTheme.accentAmberWarn
                              : LiquidGlassTheme.accentRiverOlive,
                          onTap: () {
                            if (mission.missionStatus == MissionStatus.running) {
                              mission.pauseMission(boat);
                            } else {
                              mission.resumeMission(boat);
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                mission.missionStatus == MissionStatus.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                size: 17,
                                color: mission.missionStatus == MissionStatus.running
                                    ? LiquidGlassTheme.accentAmberWarn
                                    : LiquidGlassTheme.accentRiverOlive,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  mission.missionStatus == MissionStatus.running ? 'PAUSE' : 'RESUME',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LiquidGlassButton(
                        width: 88,
                        height: 44,
                        borderRadius: BorderRadius.circular(12),
                        backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.2),
                        borderColor: LiquidGlassTheme.accentCoralDanger,
                        onTap: () => mission.cancelMission(boat),
                        child: const Center(
                          child: Text('ABORT', style: TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontWeight: FontWeight.bold, fontSize: 11.5)),
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 2. Collapsible SAFETY Section (Parts A7, E3, G1)
        _collapsibleSection(
          title: 'SAFETY',
          icon: Icons.security_rounded,
          expanded: _safetyExpanded,
          onToggle: () => setState(() => _safetyExpanded = !_safetyExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: 'Guards safe boundary using polygon ray-casting and auto Return-Home',
                child: LiquidGlassSwitchRow(
                  leadingIcon: Icons.security_rounded,
                  title: 'Virtual Geofence',
                  subtitle: 'Auto Return-Home boundary guard',
                  value: mission.geofenceArmed,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                  onChanged: (val) => mission.toggleGeofenceArmed(val),
                ),
              ),
              const SizedBox(height: 8),
              Tooltip(
                message: 'Technical status: ${mission.rthSyncStatus}',
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.sync, size: 14, color: LiquidGlassTheme.accentRiverOlive),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Return-home ready • ${mission.computedReverseRoute.length} pts',
                          style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 10.5, color: LiquidGlassTheme.accentRiverOlive),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      LiquidGlassOrb(
                        size: 28,
                        tooltip: 'Force Return-Home route sync to RivSweep',
                        accentColor: LiquidGlassTheme.accentCyanNav,
                        onTap: boat.hasLiveFeed
                            ? () {
                                mission.forceSyncRthRoute(boat);
                                LiquidGlassToast.show(context, 'Return-Home river route synced to RivSweep.');
                              }
                            : null,
                        child: const Icon(Icons.cloud_upload_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Route Tester separated & clearly labeled Simulation-Only, gated (Part A7)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: LiquidGlassTheme.accentAmberWarn.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: LiquidGlassTheme.accentAmberWarn.withOpacity(0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SIMULATION TOOL • Connected & Disarmed Only',
                      style: TextStyle(color: LiquidGlassTheme.accentAmberWarn, fontSize: 9.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    LiquidGlassButton(
                      width: double.infinity,
                      height: 42,
                      borderRadius: BorderRadius.circular(10),
                      borderColor: LiquidGlassTheme.accentAmberWarn,
                      isDisabled: routeTestReason != null,
                      tooltip: routeTestReason ?? 'Test Return-Home river routing while stationary and disarmed',
                      onTap: routeTestReason == null ? () => RthRouteTestPage.open(context) : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.alt_route_rounded,
                            size: 16,
                            color: routeTestReason == null ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              routeTestReason == null ? 'TEST RTH ROUTE' : 'TEST RTH ROUTE ($routeTestReason)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: routeTestReason == null ? Colors.white : LiquidGlassTheme.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 3. Collapsible ZONES Section
        _collapsibleSection(
          title: 'ZONES',
          icon: Icons.polyline_rounded,
          expanded: _zonesExpanded,
          onToggle: () => setState(() => _zonesExpanded = !_zonesExpanded),
          child: Column(
            children: [
              LiquidGlassButton(
                width: double.infinity,
                height: 42,
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                isSelected: isGridDrawing,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                tooltip: 'Tap map corners to define Coverage Pattern polygon',
                onTap: () => mission.setInteractionMode(
                  isGridDrawing ? MapInteractionMode.none : MapInteractionMode.drawGridPolygon,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.draw, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isGridDrawing ? 'DRAWING ACTIVE (TAP MAP)' : 'DRAW COVERAGE ZONE',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 42,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
                      isSelected: isGeofenceDrawing,
                      activeColor: LiquidGlassTheme.accentRiverOlive,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tooltip: 'Tap map corners to draw safe geofence polygon',
                      onTap: () => mission.setInteractionMode(
                        isGeofenceDrawing ? MapInteractionMode.none : MapInteractionMode.drawGeofencePolygon,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.edit_road, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              isGeofenceDrawing ? 'DRAWING...' : 'DRAW GEOFENCE',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LiquidGlassButton(
                      height: 42,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.5),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tooltip: 'Auto-detect river channel around RivSweep',
                      onTap: () async {
                        final detected = await mission.detectRiverAroundBoat(boat);
                        if (context.mounted) {
                          LiquidGlassToast.show(
                            context,
                            detected
                                ? 'Detected OSM river boundaries & synced Return-Home route!'
                                : 'Synced Return-Home route along river corridor.',
                            icon: Icons.water_rounded,
                            accentColor: LiquidGlassTheme.accentCyanNav,
                          );
                        }
                      },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.water, size: 15, color: LiquidGlassTheme.accentCyanNav),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'DETECT RIVER',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 4. Collapsible OVERLAYS Section (Parts D2, G1, G2, G3)
        _collapsibleSection(
          title: 'OVERLAYS',
          icon: Icons.layers_outlined,
          expanded: _overlaysExpanded,
          onToggle: () => setState(() => _overlaysExpanded = !_overlaysExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiquidGlassSwitchRow(
                title: 'Always show map compass',
                subtitle: 'Keep circular compass visible even when North-Up',
                value: mission.alwaysShowCompass,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (v) => mission.toggleAlwaysShowCompass(v),
              ),
              LiquidGlassSwitchRow(
                title: 'Water Quality Heatmap',
                subtitle: 'Radial turbidity index gradient',
                value: mission.showHeatmap,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (v) => mission.toggleHeatmap(v),
              ),
              LiquidGlassSwitchRow(
                title: 'River Flow Vectors',
                subtitle: 'Directional current drift arrows',
                value: mission.showFlowVectors,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (v) => mission.toggleFlowVectors(v),
              ),
              LiquidGlassSwitchRow(
                title: 'Point of No Return (PNR) Ring',
                subtitle: boat.hasLiveFeed
                    ? 'Home: ${boat.distanceToHomeMeters.toStringAsFixed(0)}m | Safe: ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)}m'
                    : 'Last known range ring',
                value: mission.showPnrRing,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (v) => mission.togglePnrRing(v),
              ),
              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 8),
                // Drawn route legend aligned cleanly with active coverage polylines (Part G3)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: Row(
                    children: [
                      Container(width: 12, height: 4, decoration: BoxDecoration(color: const Color(0xFF22C55E), borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 5),
                      const Expanded(
                        child: Text('Cleaned (Green)', style: TextStyle(color: Color(0xFF22C55E), fontSize: 10.5, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                      ),
                      Container(width: 12, height: 4, decoration: BoxDecoration(color: const Color(0xFFFACC15), borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 5),
                      const Expanded(
                        child: Text('Remaining (Yellow)', style: TextStyle(color: Color(0xFFFACC15), fontSize: 10.5, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _collapsibleSection({
    required String title,
    required IconData icon,
    required bool expanded,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Row(
              children: [
                Icon(icon, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                const SizedBox(width: 7),
                Expanded(child: Text(title, style: LiquidGlassTheme.sectionHeader)),
                Icon(
                  expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 18,
                  color: LiquidGlassTheme.textSecondary,
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            child,
          ],
        ],
      ),
    );
  }

  // ====================================================================
  // TAB 3: LOGS & DATA (Readiness Summary, Telemetry, Mission Log — Parts B2, B4, C9, D9, E3, H3)
  // ====================================================================
  Widget _buildLogsTab(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;
    final headingSol = boat.evaluateHeadingForBearing(0.0);
    final failingChecks = boat.failingPreLaunchChecks;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        8,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // GROUP 1: Pre-Launch Boat Readiness (Part B4, C9)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('PRE-LAUNCH BOAT READINESS', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
                  ),
                  ValueListenableBuilder(
                    valueListenable: AppSelfUpdateService.instance.availableUpdateNotifier,
                    builder: (_, release, __) {
                      final hasUpdate = release != null;
                      return LiquidGlassButton(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        borderRadius: BorderRadius.circular(9),
                        borderColor: hasUpdate
                            ? LiquidGlassTheme.accentAmberWarn
                            : LiquidGlassTheme.accentRiverOlive,
                        tooltip: hasUpdate
                            ? 'Tap to update RivSweep GCS to v${release.cleanVersion}'
                            : 'RivSweep GCS is up to date',
                        onTap: () => AppUpdateDialog.checkAndShow(context, userTriggered: true),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              hasUpdate ? Icons.system_update_rounded : Icons.check_circle_outline,
                              size: 12,
                              color: hasUpdate
                                  ? LiquidGlassTheme.accentAmberWarn
                                  : LiquidGlassTheme.accentRiverOlive,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              hasUpdate ? 'UPDATE v${release.cleanVersion}' : 'Up to date',
                              style: TextStyle(
                                color: hasUpdate
                                    ? LiquidGlassTheme.accentAmberWarn
                                    : LiquidGlassTheme.accentRiverOlive,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                boat.preLaunchSummaryText,
                style: TextStyle(
                  color: failingChecks.isEmpty
                      ? LiquidGlassTheme.accentRiverOlive
                      : LiquidGlassTheme.accentAmberWarn,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _readinessPill(
                    'GPS',
                    !hasLive
                        ? 'No data'
                        : (!telemetry.gpsOk ? 'NO SENSOR' : (telemetry.gpsFix ? 'OK' : 'NO FIX')),
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : ((telemetry.gpsOk && telemetry.gpsFix)
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.accentCoralDanger),
                  ),
                  _readinessPill(
                    'IMU',
                    !hasLive ? 'No data' : (telemetry.imuOk ? 'READY' : 'NO SENSOR'),
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : (telemetry.imuOk ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger),
                  ),
                  _readinessPill(
                    'BATTERY',
                    !hasLive ? 'No data' : (telemetry.battOk ? '${telemetry.batteryPct.round()}%' : 'NO SENSOR'),
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : ((telemetry.battOk && telemetry.batteryPct > 25)
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.accentCoralDanger),
                  ),
                  _readinessPill(
                    'MOTOR TEMP',
                    !hasLive ? 'No data' : (telemetry.tempOk ? '${telemetry.driverTemp.round()}°C' : 'NO SENSOR'),
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : (!telemetry.tempOk || telemetry.driverTemp > 70
                            ? LiquidGlassTheme.accentCoralDanger
                            : (telemetry.driverTemp > 55 ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentRiverOlive)),
                  ),
                  _readinessPill(
                    'RTH ROUTE',
                    mission.computedReverseRoute.length >= 2 ? '${mission.computedReverseRoute.length} PTS' : 'IDLE',
                    mission.computedReverseRoute.length >= 2 ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 2: Live Telemetry Table (Parts B2, D4, D9, E2, E3)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text('LIVE TELEMETRY', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    tooltip: 'Adjust RivSweep collection width',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Text(
                      'Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentRiverOlive),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _metricRow('RivSweep Unit', boat.boatName),
              _metricRow(
                'GPS Fix Status',
                hasLive
                    ? (!telemetry.gpsOk ? 'No GPS sensor' : (telemetry.gpsFix ? 'LOCKED (3D)' : 'NO FIX'))
                    : 'No data',
                isMissing: !hasLive || !telemetry.gpsOk,
              ),
              _metricRow(
                'Coordinates',
                hasLive && telemetry.hasValidGpsCoord
                    ? '${telemetry.lat.toStringAsFixed(5)}, ${telemetry.lng.toStringAsFixed(5)}'
                    : (hasLive ? 'Waiting GPS fix' : 'No data'),
                isMissing: !hasLive || !telemetry.hasValidGpsCoord,
              ),
              _metricRow(
                'Distance to Home',
                hasLive && telemetry.hasValidGpsCoord ? '${boat.distanceToHomeMeters.toStringAsFixed(1)} m' : 'No data',
                isMissing: !hasLive || !telemetry.hasValidGpsCoord,
              ),
              _metricRow(
                'Heading',
                hasLive
                    ? (headingSol.isAvailable ? '${headingSol.cardinalText} (${headingSol.activeSource})' : 'No IMU sensor')
                    : 'No data',
                isMissing: !hasLive || !headingSol.isAvailable,
              ),
              _metricRow(
                'Speed',
                hasLive ? (telemetry.gpsOk ? '${telemetry.speed.toStringAsFixed(2)} m/s' : 'No GPS sensor') : 'No data',
                isMissing: !hasLive || !telemetry.gpsOk,
              ),
              _metricRow(
                'Turbidity Index',
                hasLive ? (telemetry.turbOk ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : 'No sensor') : 'No data',
                isMissing: !hasLive || !telemetry.turbOk,
              ),
              _metricRow(
                'Battery',
                hasLive
                    ? (telemetry.battOk
                        ? '${telemetry.batteryV.toStringAsFixed(2)}V (${telemetry.batteryPct.toStringAsFixed(0)}%) ~${telemetry.estimatedMinutesRemaining}m'
                        : 'No sensor')
                    : 'No data',
                isMissing: !hasLive || !telemetry.battOk,
              ),
              Tooltip(
                message: 'BTS7960 dual H-bridge driver temperature sensor',
                child: _metricRow(
                  'Motor driver temp',
                  hasLive ? (telemetry.tempOk ? '${telemetry.driverTemp.toStringAsFixed(1)}°C' : 'No sensor') : 'No data',
                  isMissing: !hasLive || !telemetry.tempOk,
                ),
              ),
              _metricRow('Return-home sync', hasLive ? 'Seq #${telemetry.rthSeq} [${telemetry.rthStage}]' : 'No data', isMissing: !hasLive),
              _metricRow('Ping Latency', hasLive ? '${boat.latencyMs} ms' : 'No data', isMissing: !hasLive),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 3: Mission Log, Operator Action Audit & Field Guide (Parts A5, E3, H3)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Tooltip(
                      message: 'Stored in local SQLite telemetry & action vault',
                      child: Text('MISSION LOG & GUIDE', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  Text(
                    '$_dbCount RECORDS',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(color: LiquidGlassTheme.accentRiverOlive, fontSize: 10.5),
                  ),
                ],
              ),
              if (_actionLogs.isNotEmpty) ...[
                const SizedBox(height: 8),
                ..._actionLogs.take(4).map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        '• ${entry['action']}: ${entry['details']}',
                        style: const TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 10.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    )),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.20),
                      borderColor: LiquidGlassTheme.accentRiverOlive,
                      onTap: () async {
                        try {
                          final path = await DatabaseService.instance.exportCsv();
                          if (context.mounted) {
                            LiquidGlassToast.show(
                              context,
                              'CSV saved to: $path',
                              icon: Icons.download_done_rounded,
                              accentColor: LiquidGlassTheme.accentRiverOlive,
                            );
                          }
                          _refreshDbCount();
                        } catch (e) {
                          if (context.mounted) {
                            LiquidGlassToast.show(
                              context,
                              'Export failed: $e',
                              icon: Icons.error_outline,
                              accentColor: LiquidGlassTheme.accentCoralDanger,
                            );
                          }
                        }
                      },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.download_rounded, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text('EXPORT CSV', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    height: 44,
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.18),
                    borderColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.6),
                    onTap: () async {
                      final confirm = await showLiquidGlassDialog<bool>(
                        context: context,
                        maxWidth: 400,
                        accentColor: LiquidGlassTheme.accentCoralDanger,
                        builder: (ctx) => Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Clear Mission Log?', style: LiquidGlassTheme.cardTitle),
                            const SizedBox(height: 8),
                            const Text(
                              'This removes all recorded telemetry, drift vectors, and operator audit logs.',
                              style: LiquidGlassTheme.body,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                LiquidGlassButton(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel', style: LiquidGlassTheme.buttonLabel),
                                ),
                                const SizedBox(width: 8),
                                LiquidGlassButton(
                                  borderRadius: BorderRadius.circular(10),
                                  backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.28),
                                  borderColor: LiquidGlassTheme.accentCoralDanger,
                                  onTap: () => Navigator.pop(ctx, true),
                                  child: const Text('Clear Logs', style: TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontWeight: FontWeight.bold, fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await DatabaseService.instance.clearAllLogs();
                        await DatabaseService.instance.logOperatorAction('CLEAR_LOGS', 'Mission log cleared');
                        _refreshDbCount();
                      }
                    },
                    child: const Text('CLEAR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentCoralDanger)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiquidGlassButton(
                width: double.infinity,
                height: 44,
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.55),
                onTap: () => OperatorGuidePage.open(context),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 16, color: LiquidGlassTheme.accentCyanNav),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text('OPEN OPERATOR FIELD GUIDE', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Inline FIRMWARE panel inside dock tab 3 (Part C1).
  Widget _buildFirmwareLauncherTab(BoatProvider boat) {
    return EspFirmwareCenterPanel(
      inline: true,
      onClose: () => widget.onTabChanged(0),
      scrollController: widget.scrollController,
    );
  }

  Widget _readinessPill(String title, String status, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.65), width: 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: const TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 8.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(
            status,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value, {bool isMissing = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: LiquidGlassTheme.body.copyWith(fontSize: 11), overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: LiquidGlassTheme.telemetryReadout.copyWith(
              fontSize: 11,
              color: isMissing ? LiquidGlassTheme.textMuted : LiquidGlassTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  void _showBoatWidthDialog(BuildContext context, MissionProvider mission) {
    final controller = TextEditingController(text: mission.boatWidthMeters.toStringAsFixed(2));
    showLiquidGlassDialog<void>(
      context: context,
      maxWidth: 430,
      accentColor: LiquidGlassTheme.accentRiverOlive,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.straighten_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'COVERAGE SWATH WIDTH',
                  style: LiquidGlassTheme.cardTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Enter RivSweep collection width (Width m). Coverage pattern spacing updates automatically.',
            style: LiquidGlassTheme.body,
          ),
          const SizedBox(height: 14),
          LiquidGlassInput(
            controller: controller,
            label: 'Swath Width (Meters)',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            suffixText: 'm',
          ),
          const SizedBox(height: 12),
          const Text('QUICK PRESETS:', style: LiquidGlassTheme.sectionHeader),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [0.50, 0.85, 1.00, 1.20, 1.50, 2.00].map((preset) {
              final isSelected = (mission.boatWidthMeters - preset).abs() < 0.01;
              return LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                isSelected: isSelected,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onTap: () => controller.text = preset.toStringAsFixed(2),
                child: Text(
                  '${preset.toStringAsFixed(2)}m',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isSelected ? LiquidGlassTheme.accentRiverOlive : Colors.white),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(ctx).pop(),
                child: const Text('CANCEL', style: LiquidGlassTheme.buttonLabel),
              ),
              const SizedBox(width: 8),
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.25),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                onTap: () {
                  final val = double.tryParse(controller.text);
                  if (val != null && val >= 0.2 && val <= 10.0) {
                    mission.setBoatWidthMeters(val);
                    Navigator.of(ctx).pop();
                    LiquidGlassToast.show(
                      context,
                      'Boat swath width updated to ${val.toStringAsFixed(2)}m',
                      icon: Icons.straighten_rounded,
                      accentColor: LiquidGlassTheme.accentRiverOlive,
                    );
                  }
                },
                child: const Text(
                  'APPLY',
                  style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DriveCompassDialPainter extends CustomPainter {
  final double headingDeg;
  final Color needleColor;
  final bool isLive;

  const _DriveCompassDialPainter({
    required this.headingDeg,
    required this.needleColor,
    required this.isLive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withOpacity(0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // North tick
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy - radius + 4),
      Paint()
        ..color = LiquidGlassTheme.accentCoralDanger.withOpacity(0.9)
        ..strokeWidth = 1.6,
    );

    if (isLive) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(headingDeg * 3.1415926535 / 180.0);

      final path = Path()
        ..moveTo(0, -(radius - 4))
        ..lineTo(4.5, 4)
        ..lineTo(0, 1.5)
        ..lineTo(-4.5, 4)
        ..close();

      canvas.drawPath(path, Paint()..color = needleColor);
      canvas.restore();
    } else {
      canvas.drawCircle(center, 3, Paint()..color = needleColor.withOpacity(0.55));
    }
  }

  @override
  bool shouldRepaint(_DriveCompassDialPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg ||
      oldDelegate.needleColor != needleColor ||
      oldDelegate.isLive != isLive;
}
