import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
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

  @override
  void initState() {
    super.initState();
    _refreshDbCount();
  }

  Future<void> _refreshDbCount() async {
    final count = await DatabaseService.instance.getTelemetryCount();
    if (mounted) {
      setState(() => _dbCount = count);
    }
  }

  void _handleTabTap(int idx) {
    if (idx == 3) {
      EspFirmwareCenterPage.open(context);
      return;
    }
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
  // TAB 1: DRIVE (3 Clean recessedWell Groups — Manual Piloting & Hardware)
  // ====================================================================
  Widget _buildDriveTab(BoatProvider boat, MissionProvider mission) {
    final isAnchorActive = boat.telemetry.mode == 'ANCHOR';
    final conveyorState = boat.telemetry.conveyor;
    final int conveyorIdx = conveyorState == -1 ? 0 : (conveyorState == 0 ? 1 : 2);
    final int headlightIdx = boat.headlightMode == 'AUTO' ? 0 : (boat.headlightMode == 'ON' ? 1 : 2);

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        6,
        widget.compact ? 10 : 12,
        14,
      ),
      children: [
        // GROUP 1: Propulsion & Steering
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PROPULSION & STEERING', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 8),
              Center(
                child: LiquidGlassJoystick(
                  size: 136,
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
                    'L: ${boat.leftMotorPwm} | R: ${boat.rightMotorPwm}',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: LiquidGlassTheme.accentRiverOlive,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _buildPwmBar('L', boat.leftMotorPwm),
              const SizedBox(height: 5),
              _buildPwmBar('R', boat.rightMotorPwm),
              const SizedBox(height: 8),

              // Max Speed Limiter Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'MAX SPEED LIMITER',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${(boat.speedLimit * 100).round()}%',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: LiquidGlassTheme.accentCyanNav,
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
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (val) => boat.setSpeedLimit(val),
              ),
              const SizedBox(height: 6),

              // Motor Trim Balance Slider + Separated Reset
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'MOTOR TRIM BALANCE',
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
                      color: LiquidGlassTheme.accentAmberWarn,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    onTap: () => boat.resetTrim(),
                    borderRadius: BorderRadius.circular(8),
                    borderColor: LiquidGlassTheme.accentAmberWarn.withOpacity(0.45),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: const Text(
                      'RESET',
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentAmberWarn),
                    ),
                  ),
                ],
              ),
              LiquidGlassSlider(
                value: boat.trimBalance,
                min: -0.20,
                max: 0.20,
                divisions: 20,
                activeColor: LiquidGlassTheme.accentAmberWarn,
                onChanged: (val) => boat.setTrimBalance(val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // GROUP 2: Cleaning & Deck Hardware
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
                      'CONVEYOR SWEEP (${mission.boatWidthMeters.toStringAsFixed(2)}m)',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.5),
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
              const SizedBox(height: 8),
              LiquidGlassSegmentedControl(
                selectedIndex: conveyorIdx,
                items: const ['REVERSE', 'STOP', 'FORWARD'],
                icons: const [Icons.fast_rewind_rounded, Icons.stop_rounded, Icons.play_arrow_rounded],
                height: 40,
                activeColor: conveyorState == 1
                    ? LiquidGlassTheme.accentRiverOlive
                    : (conveyorState == -1 ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCoralDanger),
                onSelect: (idx) => boat.sendConveyor(idx == 0 ? -1 : (idx == 1 ? 0 : 1)),
              ),
              const SizedBox(height: 8),

              const Text('HEADLIGHTS', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 6),
              LiquidGlassSegmentedControl(
                selectedIndex: headlightIdx,
                items: const ['AUTO', 'ON', 'OFF'],
                icons: const [Icons.auto_awesome, Icons.lightbulb_rounded, Icons.lightbulb_outline],
                height: 36,
                activeColor: LiquidGlassTheme.accentAmberWarn,
                onSelect: (idx) => boat.setHeadlights(['AUTO', 'ON', 'OFF'][idx]),
              ),
              const SizedBox(height: 6),

              LiquidGlassSwitchRow(
                leadingIcon: Icons.eco_outlined,
                title: 'Eco Mode',
                subtitle: 'Low-rate 0.2 Hz telemetry to save battery',
                value: boat.isEcoMode,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (_) => boat.toggleEcoMode(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // GROUP 3: Station Keeping & Home
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('STATION KEEPING & HOME', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      isSelected: isAnchorActive,
                      activeColor: LiquidGlassTheme.accentAmberWarn,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onTap: () => boat.toggleAnchor(),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isAnchorActive ? Icons.anchor : Icons.anchor_outlined,
                            size: 16,
                            color: isAnchorActive ? LiquidGlassTheme.accentAmberWarn : Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              isAnchorActive ? 'RELEASE ANCHOR' : 'ANCHOR HOLD',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isAnchorActive ? LiquidGlassTheme.accentAmberWarn : Colors.white,
                              ),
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
                      borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.55),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onTap: () {
                        final current = LatLng(boat.telemetry.lat, boat.telemetry.lng);
                        boat.setHome(current);
                        LiquidGlassToast.show(
                          context,
                          'Home dock set to boat GPS coordinates.',
                          icon: Icons.home_work_rounded,
                          accentColor: LiquidGlassTheme.accentCyanNav,
                        );
                      },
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
                borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.4),
                onTap: () {
                  final op = DeviceLocationService.instance.currentCoord;
                  if (op != null) {
                    boat.setHome(op);
                    LiquidGlassToast.show(
                      context,
                      'Home dock updated to your device GPS.',
                      icon: Icons.person_pin_circle_rounded,
                      accentColor: LiquidGlassTheme.accentCyanNav,
                    );
                  } else {
                    LiquidGlassToast.show(
                      context,
                      'Device GPS not yet locked. Waiting for location fix...',
                      icon: Icons.gps_not_fixed_rounded,
                      accentColor: LiquidGlassTheme.accentAmberWarn,
                    );
                  }
                },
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
  // TAB 2: MISSION (4 Clean recessedWell Groups)
  // ====================================================================
  Widget _buildMissionTab(BoatProvider boat, MissionProvider mission) {
    final bool isTapActive = mission.interactionMode == MapInteractionMode.tapToNavigate;
    final bool isGridDrawing = mission.interactionMode == MapInteractionMode.drawGridPolygon;
    final bool isGeofenceDrawing = mission.interactionMode == MapInteractionMode.drawGeofencePolygon;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        8,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // GROUP 1: Waypoint Navigation
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiquidGlassSwitchRow(
                leadingIcon: Icons.touch_app_outlined,
                title: 'Tap-to-Navigate',
                subtitle: 'Tap river map to steer deterministically',
                value: isTapActive,
                activeColor: LiquidGlassTheme.accentCyanNav,
                onChanged: (val) => mission.setInteractionMode(
                  val ? MapInteractionMode.tapToNavigate : MapInteractionMode.none,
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
                  height: 42,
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
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 2: Lawnmower Grid Sweep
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
                    child: Row(
                      children: [
                        Icon(Icons.cleaning_services_outlined, color: LiquidGlassTheme.accentRiverOlive, size: 17),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text('LAWNMOWER SWEEP', style: LiquidGlassTheme.cardTitle, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    borderColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.5),
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${mission.boatWidthMeters.toStringAsFixed(2)}m TRACKS',
                          style: LiquidGlassTheme.sectionHeader.copyWith(fontSize: 9.5, color: LiquidGlassTheme.accentRiverOlive),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.edit, size: 10, color: LiquidGlassTheme.accentRiverOlive),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiquidGlassButton(
                width: double.infinity,
                height: 44,
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                isSelected: isGridDrawing,
                activeColor: LiquidGlassTheme.accentRiverOlive,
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
                        isGridDrawing ? 'DRAWING ACTIVE (TAP MAP)' : 'DRAW CLEANING ZONE',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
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
                          ? 'SWEEPING'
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
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      mission.startMission(boat);
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.play_arrow_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 18),
                        SizedBox(width: 6),
                        Text('START SWEEP', style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontWeight: FontWeight.bold, fontSize: 12)),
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
        const SizedBox(height: 10),

        // GROUP 3: Virtual Geofence & River Routing
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiquidGlassSwitchRow(
                leadingIcon: Icons.security_rounded,
                title: 'Virtual Geofence',
                subtitle: 'Ray-casting Auto-RTH boundary guard',
                value: mission.geofenceArmed,
                activeColor: LiquidGlassTheme.accentAmberWarn,
                onChanged: (val) => mission.toggleGeofenceArmed(val),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 42,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: LiquidGlassTheme.accentAmberWarn.withOpacity(0.5),
                      isSelected: isGeofenceDrawing,
                      activeColor: LiquidGlassTheme.accentAmberWarn,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      onTap: () => mission.setInteractionMode(
                        isGeofenceDrawing ? MapInteractionMode.none : MapInteractionMode.drawGeofencePolygon,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.edit_road, size: 15, color: LiquidGlassTheme.accentAmberWarn),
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
                      onTap: () async {
                        final detected = await mission.detectRiverAroundBoat(boat);
                        if (context.mounted) {
                          LiquidGlassToast.show(
                            context,
                            detected
                                ? 'Detected OSM river boundaries & synced RTH route!'
                                : 'Synced RTH route along river channel corridor.',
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
              const SizedBox(height: 8),

              // RTH Sync Status Pill
              Container(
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
                        'RTH SYNC: ${mission.rthSyncStatus}',
                        style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 10.5, color: LiquidGlassTheme.accentRiverOlive),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    LiquidGlassOrb(
                      size: 28,
                      tooltip: 'Force RTH Route Sync Now',
                      accentColor: LiquidGlassTheme.accentCyanNav,
                      onTap: () {
                        mission.forceSyncRthRoute(boat);
                        LiquidGlassToast.show(context, 'RTH river route synced to ESP32.');
                      },
                      child: const Icon(Icons.cloud_upload_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // 2-Click Route Tester Entry
              LiquidGlassButton(
                width: double.infinity,
                height: 44,
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentCyanNav,
                backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.18),
                onTap: () => RthRouteTestPage.open(context),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.alt_route_rounded, size: 17, color: LiquidGlassTheme.accentCyanNav),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'TEST RTH ROUTE (2-CLICK MAP)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentCyanNav),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 4: Map Visualization Overlays
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('MAP VISUALIZATION OVERLAYS', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 6),
              LiquidGlassSwitchRow(
                title: 'Water Quality Heatmap',
                subtitle: 'Radial turbidity index gradient',
                value: mission.showHeatmap,
                onChanged: (v) => mission.toggleHeatmap(v),
              ),
              LiquidGlassSwitchRow(
                title: 'River Flow Vectors',
                subtitle: 'Directional current drift arrows',
                value: mission.showFlowVectors,
                onChanged: (v) => mission.toggleFlowVectors(v),
              ),
              LiquidGlassSwitchRow(
                title: 'Point of No Return (PNR) Ring',
                subtitle: 'Home: ${boat.distanceToHomeMeters.toStringAsFixed(0)}m | Safe: ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)}m',
                value: mission.showPnrRing,
                onChanged: (v) => mission.togglePnrRing(v),
              ),
              const SizedBox(height: 8),

              // Cleaned (Green) / Remaining (Yellow) Route Legend
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.10)),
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
              const SizedBox(height: 10),
              const Text('MAP TILE STYLE', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _mapStyleChip(mission, MapStyleMode.darkTrueColor, 'TRUE DARK', Icons.nightlight_round),
                  _mapStyleChip(mission, MapStyleMode.darkInverted, 'CLASSIC DARK', Icons.invert_colors),
                  _mapStyleChip(mission, MapStyleMode.lightDaylight, 'DAYLIGHT', Icons.wb_sunny_outlined),
                  _mapStyleChip(mission, MapStyleMode.satellite, 'SATELLITE', Icons.satellite_alt_outlined),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mapStyleChip(MissionProvider mission, MapStyleMode mode, String label, IconData icon) {
    final isSelected = mission.mapStyleMode == mode;
    return LiquidGlassButton(
      onTap: () => mission.setMapStyleMode(mode),
      isSelected: isSelected,
      activeColor: LiquidGlassTheme.accentRiverOlive,
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: isSelected ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textSecondary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : LiquidGlassTheme.textSecondary,
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // TAB 3: LOGS & DATA (3 Clean recessedWell Groups — Zero Wi-Fi/Firmware)
  // ====================================================================
  Widget _buildLogsTab(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        8,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // GROUP 1: Pre-Launch Boat Readiness Strip + Compact GCS App Updater Badge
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
                  LiquidGlassButton(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    borderRadius: BorderRadius.circular(9),
                    borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.55),
                    tooltip: 'Check RivSweep GCS App Updates',
                    onTap: () => AppUpdateDialog.checkAndShow(context, userTriggered: true),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.system_update_rounded, size: 12, color: LiquidGlassTheme.accentCyanNav),
                        SizedBox(width: 4),
                        Text(
                          'APP v${AppSelfUpdateService.kAppInstalledVersion} • UPDATE',
                          style: TextStyle(
                            color: LiquidGlassTheme.accentCyanNav,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _readinessPill(
                    'GPS',
                    hasLive ? (telemetry.gpsFix ? 'OK' : 'WARN') : 'OFF',
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : (telemetry.gpsFix ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger),
                  ),
                  _readinessPill(
                    'IMU',
                    hasLive ? 'READY' : 'OFF',
                    hasLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                  ),
                  _readinessPill(
                    'BATTERY',
                    hasLive ? '${telemetry.batteryPct.round()}%' : '--%',
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : (telemetry.batteryPct > 25 ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger),
                  ),
                  _readinessPill(
                    'DRV TEMP',
                    hasLive ? '${telemetry.driverTemp.round()}°C' : '--°C',
                    !hasLive
                        ? LiquidGlassTheme.textMuted
                        : (telemetry.driverTemp > 70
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

        // GROUP 2: Live Boat Telemetry Table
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
                    child: Text('LIVE BOAT TELEMETRY', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
                  ),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Text(
                      'WIDTH: ${mission.boatWidthMeters.toStringAsFixed(2)}m',
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentCyanNav),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _metricRow('Boat Name', boat.boatName),
              _metricRow('GPS Fix Status', hasLive ? (telemetry.gpsFix ? 'LOCKED (3D)' : 'NO FIX') : 'NO LINK'),
              _metricRow('Coordinates', hasLive ? '${telemetry.lat.toStringAsFixed(5)}, ${telemetry.lng.toStringAsFixed(5)}' : '--, --'),
              _metricRow('Distance to Home', hasLive ? '${boat.distanceToHomeMeters.toStringAsFixed(1)} m' : '-- m'),
              _metricRow('IMU Yaw / Speed', hasLive ? '${telemetry.yaw.toStringAsFixed(1)}° • ${telemetry.speed.toStringAsFixed(2)} m/s' : '--'),
              _metricRow('Turbidity Index', hasLive ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '-- NTU'),
              _metricRow('Battery', hasLive ? '${telemetry.batteryV.toStringAsFixed(2)}V (${telemetry.batteryPct.toStringAsFixed(0)}%) ~${telemetry.estimatedMinutesRemaining}m' : '--%'),
              _metricRow('BTS7960 Temp', hasLive ? '${telemetry.driverTemp.toStringAsFixed(1)}°C' : '--.-°C'),
              _metricRow('RTH Sync & Stage', hasLive ? 'Seq #${telemetry.rthSeq} [${telemetry.rthStage}]' : '--'),
              _metricRow('Ping Latency', hasLive ? '${boat.latencyMs} ms' : '-- ms'),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 3: SQLite Mission Vault & Field Guide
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
                    child: Text('SQLITE MISSION VAULT & GUIDE', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
                  ),
                  Text(
                    '$_dbCount RECORDS',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(color: LiquidGlassTheme.accentRiverOlive, fontSize: 10.5),
                  ),
                ],
              ),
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
                            const Text('Clear All Telemetry Logs?', style: LiquidGlassTheme.cardTitle),
                            const SizedBox(height: 8),
                            const Text(
                              'This removes all telemetry and drift vector records from SQLite.',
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

  Widget _buildFirmwareLauncherTab(BoatProvider boat) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(16),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.memory_rounded, size: 32, color: LiquidGlassTheme.accentRiverOlive),
              const SizedBox(height: 10),
              const Text('ESP32 FIRMWARE & SOFTWARE CENTER', style: LiquidGlassTheme.cardTitle, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(
                'Active Boat: ${boat.boatName} • FW v${boat.telemetry.fwVer}',
                style: LiquidGlassTheme.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              LiquidGlassButton(
                width: double.infinity,
                height: 46,
                borderRadius: BorderRadius.circular(12),
                backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.24),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                onTap: () => EspFirmwareCenterPage.open(context),
                child: const Text('OPEN FIRMWARE CENTER', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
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

  Widget _metricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: LiquidGlassTheme.body.copyWith(fontSize: 11), overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(value, style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11)),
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
                  'CATAMARAN SWATH WIDTH',
                  style: LiquidGlassTheme.cardTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Enter the physical conveyor swath width. Lawnmower sweep row spacing updates automatically.',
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
