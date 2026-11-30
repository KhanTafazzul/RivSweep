import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/database_service.dart';
import '../services/device_location_service.dart';
import 'connection_modal.dart';
import 'firmware_update_section.dart';
import 'joystick_pad.dart';
import 'liquid_glass.dart';
import 'rth_route_test_dialog.dart';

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
      setState(() {
        _dbCount = count;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();

    return Column(
      children: [
        if (widget.showSegmentedHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: LiquidGlassSegmentedBar(
              selectedIndex: widget.selectedTab,
              items: const ['DRIVE', 'MISSION', 'DATA'],
              icons: const [Icons.gamepad, Icons.alt_route, Icons.analytics_outlined],
              onSelect: widget.onTabChanged,
              height: widget.compact ? 42 : 46,
            ),
          ),
        ],
        Expanded(
          child: AnimatedSwitcher(
            duration: LiquidGlassTheme.regularMotion,
            switchInCurve: LiquidGlassTheme.springCurve,
            switchOutCurve: Curves.easeIn,
            child: KeyedSubtree(
              key: ValueKey<int>(widget.selectedTab),
              child: _buildSelectedTab(widget.selectedTab, boat, mission),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedTab(int index, BoatProvider boat, MissionProvider mission) {
    switch (index) {
      case 0:
        return _buildDriveTab(boat);
      case 1:
        return _buildMissionTab(boat, mission);
      case 2:
      default:
        return _buildDataTab(boat, mission);
    }
  }

  // ====================================================================
  // TAB 1: DRIVE CONTROLS (Tactile Joystick, PWM meters, 3-state conveyor)
  // ====================================================================
  Widget _buildDriveTab(BoatProvider boat) {
    final isAnchorActive = boat.telemetry.mode == 'ANCHOR';
    final conveyorState = boat.telemetry.conveyor; // 1 = FWD, -1 = REV, 0 = STOP
    final String conveyorText = conveyorState == 1 ? 'FORWARD' : (conveyorState == -1 ? 'REVERSE' : 'STOP');

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 14,
        12,
        widget.compact ? 12 : 14,
        28,
      ),
      children: [
        // 1. Virtual Claymorphic Joystick
        Center(
          child: VirtualClaymorphicJoystick(
            size: widget.compact ? 160 : 180,
            onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Dual PWM Live Output Meters
        LiquidGlassContainer(
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'MOTOR PWM POWER',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'L: ${boat.leftMotorPwm} | R: ${boat.rightMotorPwm}',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: LiquidGlassTheme.accentRiverOlive,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildPwmBar('L', boat.leftMotorPwm),
              const SizedBox(height: 6),
              _buildPwmBar('R', boat.rightMotorPwm),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Max Speed Limiter Slider
        LiquidGlassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('MAX SPEED LIMITER', style: LiquidGlassTheme.sectionHeader),
                  Text(
                    '${(boat.speedLimit * 100).toStringAsFixed(0)}%',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: LiquidGlassTheme.accentCyanNav,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: LiquidGlassTheme.accentRiverOlive,
                  inactiveTrackColor: Colors.white.withOpacity(0.12),
                  thumbColor: Colors.white,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  trackHeight: 3.5,
                ),
                child: Slider(
                  value: boat.speedLimit,
                  min: 0.40,
                  max: 1.00,
                  divisions: 6,
                  onChanged: (val) => boat.setSpeedLimit(val),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. 3-State Front Conveyor Belt (0.85m Width)
        LiquidGlassContainer(
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'CONVEYOR SWEEP (0.85m)',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      conveyorText,
                      style: LiquidGlassTheme.telemetryReadout.copyWith(
                        fontSize: 10.5,
                        color: conveyorState == 1
                            ? LiquidGlassTheme.accentRiverOlive
                            : (conveyorState == -1
                                ? LiquidGlassTheme.accentAmberWarn
                                : LiquidGlassTheme.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: Row(
                  children: [
                    _conveyorSegment('REVERSE', Icons.fast_rewind, conveyorState == -1, () => boat.sendConveyor(-1)),
                    const SizedBox(width: 6),
                    _conveyorSegment('STOP', Icons.stop_circle_outlined, conveyorState == 0, () => boat.sendConveyor(0)),
                    const SizedBox(width: 6),
                    _conveyorSegment('FORWARD', Icons.play_arrow, conveyorState == 1, () => boat.sendConveyor(1)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5. Motor Trim Balance Slider
        LiquidGlassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'MOTOR TRIM BALANCE',
                      style: LiquidGlassTheme.sectionHeader,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    children: [
                      Text(
                        boat.trimBalance > 0
                            ? '+${(boat.trimBalance * 100).toStringAsFixed(0)}% R'
                            : (boat.trimBalance < 0
                                ? '${(boat.trimBalance * 100).toStringAsFixed(0)}% L'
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
                        borderColor: Colors.white12,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: const Text(
                          'RESET',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: LiquidGlassTheme.accentAmberWarn,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: LiquidGlassTheme.accentAmberWarn,
                  inactiveTrackColor: Colors.white.withOpacity(0.12),
                  thumbColor: Colors.white,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  trackHeight: 3.0,
                ),
                child: Slider(
                  value: boat.trimBalance,
                  min: -0.20,
                  max: 0.20,
                  divisions: 20,
                  onChanged: (val) => boat.setTrimBalance(val),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 6. Dual 46px Action Cards: ANCHOR HOLD & SET HOME HERE (+ MY DEVICE)
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 46,
                child: LiquidGlassButton(
                  onTap: () => boat.toggleAnchor(),
                  activeColor: LiquidGlassTheme.accentAmberWarn,
                  isSelected: isAnchorActive,
                  borderRadius: BorderRadius.circular(14),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isAnchorActive ? Icons.anchor : Icons.anchor_outlined,
                        size: 18,
                        color: isAnchorActive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isAnchorActive ? 'ANCHORED • RELEASE' : 'ANCHOR HOLD',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: LiquidGlassTheme.buttonLabel.copyWith(
                            fontSize: 11.5,
                            color: isAnchorActive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 46,
                child: LiquidGlassButton(
                  onTap: () {
                    final current = LatLng(boat.telemetry.lat, boat.telemetry.lng);
                    boat.setHome(current);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Home dock set to boat coordinates.')),
                    );
                  },
                  activeColor: LiquidGlassTheme.accentCyanNav,
                  borderRadius: BorderRadius.circular(14),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.home_work_outlined, size: 18, color: LiquidGlassTheme.accentCyanNav),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'SET HOME HERE',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Set Home at Operator Device (46px uniform height)
        SizedBox(
          height: 46,
          child: LiquidGlassButton(
            onTap: () {
              final op = DeviceLocationService.instance.currentCoord;
              if (op != null) {
                boat.setHome(op);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Home dock set to Operator Laptop/Phone location.')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Device location not yet locked. Waiting for GPS...')),
                );
              }
            },
            borderRadius: BorderRadius.circular(12),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_pin_circle_outlined, size: 16, color: Color(0xFF38BDF8)),
                SizedBox(width: 7),
                Text(
                  'SET HOME AT MY DEVICE (GPS)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFBAE6FD)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPwmBar(String side, int pwm) {
    final double norm = (pwm.abs() / 255.0).clamp(0.0, 1.0);
    final Color barColor = pwm >= 0 ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger;

    return Row(
      children: [
        SizedBox(
          width: 14,
          child: Text(
            side,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: LiquidGlassTheme.textSecondary),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 7,
              color: Colors.white.withOpacity(0.08),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: norm,
                child: Container(color: barColor),
              ),
            ),
          ),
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

  Widget _conveyorSegment(String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: LiquidGlassButton(
        onTap: onTap,
        isSelected: active,
        activeColor: label == 'FORWARD'
            ? LiquidGlassTheme.accentRiverOlive
            : (label == 'REVERSE' ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCoralDanger),
        borderRadius: BorderRadius.circular(12),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? Colors.white : LiquidGlassTheme.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: active ? FontWeight.bold : FontWeight.w600,
                  color: active ? Colors.white : LiquidGlassTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ====================================================================
  // TAB 2: MISSION TAB (Tap-Nav, Lawnmower Grid, Geofence, Visualization)
  // ====================================================================
  Widget _buildMissionTab(BoatProvider boat, MissionProvider mission) {
    final bool isTapActive = mission.interactionMode == MapInteractionMode.tapToNavigate;
    final bool isGridDrawing = mission.interactionMode == MapInteractionMode.drawGridPolygon;
    final bool isGeofenceDrawing = mission.interactionMode == MapInteractionMode.drawGeofencePolygon;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 14,
        12,
        widget.compact ? 12 : 14,
        28,
      ),
      children: [
        // 1. Tap to Navigate Card
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.touch_app_outlined, color: LiquidGlassTheme.accentCyanNav, size: 18),
                      SizedBox(width: 8),
                      Text('TAP-TO-NAVIGATE', style: LiquidGlassTheme.cardTitle),
                    ],
                  ),
                  Switch(
                    value: isTapActive,
                    activeColor: LiquidGlassTheme.accentRiverOlive,
                    onChanged: (val) {
                      mission.setInteractionMode(val ? MapInteractionMode.tapToNavigate : MapInteractionMode.none);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Tap anywhere on the river to command boat to steer deterministically.',
                style: LiquidGlassTheme.body,
              ),
              if (mission.tapWaypoint != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 16, color: LiquidGlassTheme.accentCyanNav),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'TARGET: ${mission.tapWaypoint!.latitude.toStringAsFixed(5)}, ${mission.tapWaypoint!.longitude.toStringAsFixed(5)}',
                          style: LiquidGlassTheme.telemetryReadout.copyWith(
                            color: LiquidGlassTheme.accentCyanNav,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: LiquidGlassButton(
                    onTap: () => mission.clearTapWaypoint(),
                    borderRadius: BorderRadius.circular(12),
                    borderColor: LiquidGlassTheme.accentCoralDanger,
                    child: const Center(
                      child: Text(
                        'CANCEL WAYPOINT',
                        style: TextStyle(
                          color: LiquidGlassTheme.accentCoralDanger,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Lawnmower Grid Sweeper (0.85m tracks)
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.cleaning_services_outlined, color: LiquidGlassTheme.accentRiverOlive, size: 18),
                      SizedBox(width: 8),
                      Text('LAWNMOWER SWEEP', style: LiquidGlassTheme.cardTitle),
                    ],
                  ),
                  InkWell(
                    onTap: () => _showBoatWidthDialog(context, mission),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.5), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${mission.boatWidthMeters.toStringAsFixed(2)}m SPACING',
                            style: LiquidGlassTheme.sectionHeader.copyWith(
                              fontSize: 9.5,
                              color: LiquidGlassTheme.accentRiverOlive,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.edit, size: 10, color: LiquidGlassTheme.accentRiverOlive),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Draw a polygon around floating litter. Generates parallel paths matching conveyor belt.',
                style: LiquidGlassTheme.body,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: LiquidGlassButton(
                  onTap: () {
                    mission.setInteractionMode(
                      isGridDrawing ? MapInteractionMode.none : MapInteractionMode.drawGridPolygon,
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentRiverOlive,
                  isSelected: isGridDrawing,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.draw, size: 17, color: LiquidGlassTheme.accentRiverOlive),
                      const SizedBox(width: 8),
                      Text(
                        isGridDrawing ? 'DRAWING ACTIVE (TAP MAP)' : 'DRAW CLEANING ZONE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (mission.currentWaypointIndex / mission.lawnmowerWaypoints.length).clamp(0.0, 1.0),
                  backgroundColor: Colors.white.withOpacity(0.1),
                  color: LiquidGlassTheme.accentRiverOlive,
                  minHeight: 5,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'WP ${mission.currentWaypointIndex + 1} / ${mission.lawnmowerWaypoints.length}',
                      style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11),
                    ),
                    Text(
                      mission.missionStatus == MissionStatus.running
                          ? 'SWEEPING'
                          : (mission.missionStatus == MissionStatus.paused ? 'PAUSED' : 'READY'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: mission.missionStatus == MissionStatus.running
                            ? LiquidGlassTheme.accentRiverOlive
                            : (mission.missionStatus == MissionStatus.paused
                                ? LiquidGlassTheme.accentAmberWarn
                                : Colors.white70),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Primary Action Button: START SWEEP -> PAUSE SWEEP <-> RESUME SWEEP + ABORT
                if (mission.missionStatus == MissionStatus.idle || mission.missionStatus == MissionStatus.completed)
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: LiquidGlassButton(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        mission.startMission(boat);
                      },
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                      borderColor: LiquidGlassTheme.accentRiverOlive,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_arrow_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'START SWEEP',
                            style: TextStyle(
                              color: LiquidGlassTheme.accentRiverOlive,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      // PAUSE / RESUME Button
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: LiquidGlassButton(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              if (mission.missionStatus == MissionStatus.running) {
                                mission.pauseMission(boat);
                              } else {
                                mission.resumeMission(boat);
                              }
                            },
                            borderRadius: BorderRadius.circular(12),
                            backgroundColor: (mission.missionStatus == MissionStatus.running
                                    ? LiquidGlassTheme.accentAmberWarn
                                    : LiquidGlassTheme.accentRiverOlive)
                                .withOpacity(0.2),
                            borderColor: mission.missionStatus == MissionStatus.running
                                ? LiquidGlassTheme.accentAmberWarn
                                : LiquidGlassTheme.accentRiverOlive,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  mission.missionStatus == MissionStatus.running
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: mission.missionStatus == MissionStatus.running
                                      ? LiquidGlassTheme.accentAmberWarn
                                      : LiquidGlassTheme.accentRiverOlive,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  mission.missionStatus == MissionStatus.running ? 'PAUSE SWEEP' : 'RESUME SWEEP',
                                  style: TextStyle(
                                    color: mission.missionStatus == MissionStatus.running
                                        ? LiquidGlassTheme.accentAmberWarn
                                        : LiquidGlassTheme.accentRiverOlive,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // ABORT Button
                      SizedBox(
                        width: 95,
                        height: 46,
                        child: LiquidGlassButton(
                          onTap: () {
                            HapticFeedback.heavyImpact();
                            mission.cancelMission(boat);
                          },
                          borderRadius: BorderRadius.circular(12),
                          backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.2),
                          borderColor: LiquidGlassTheme.accentCoralDanger,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.stop_rounded, color: LiquidGlassTheme.accentCoralDanger, size: 16),
                              SizedBox(width: 4),
                              Text(
                                'ABORT',
                                style: TextStyle(
                                  color: LiquidGlassTheme.accentCoralDanger,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Virtual Geofence & River Routing Card
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.security, color: LiquidGlassTheme.accentAmberWarn, size: 18),
                      SizedBox(width: 8),
                      Text('VIRTUAL GEOFENCE', style: LiquidGlassTheme.cardTitle),
                    ],
                  ),
                  Switch(
                    value: mission.geofenceArmed,
                    activeColor: LiquidGlassTheme.accentRiverOlive,
                    onChanged: (val) => mission.toggleGeofenceArmed(val),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Ray-casting boundary. Triggers emergency Auto-RTH if boat drifts outside.',
                style: LiquidGlassTheme.body,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: LiquidGlassButton(
                        onTap: () {
                          mission.setInteractionMode(
                            isGeofenceDrawing ? MapInteractionMode.none : MapInteractionMode.drawGeofencePolygon,
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        borderColor: Colors.white.withOpacity(0.18),
                        isSelected: isGeofenceDrawing,
                        activeColor: LiquidGlassTheme.accentAmberWarn,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.edit_road, size: 16, color: LiquidGlassTheme.accentAmberWarn),
                            const SizedBox(width: 6),
                            Text(
                              isGeofenceDrawing ? 'DRAWING...' : 'DRAW GEOFENCE',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: LiquidGlassButton(
                        onTap: () async {
                          final detected = await mission.detectRiverAroundBoat(boat);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(detected
                                    ? 'Detected river boundaries from OSM & synced RTH route!'
                                    : 'Synced RTH route along river channel corridor.'),
                              ),
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        borderColor: Colors.white.withOpacity(0.18),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.water, size: 16, color: LiquidGlassTheme.accentCyanNav),
                            SizedBox(width: 6),
                            Text(
                              'DETECT RIVER (OSM)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // RTH Sync Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.sync, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'RTH SYNC: ${mission.rthSyncStatus}',
                        style: LiquidGlassTheme.telemetryReadout.copyWith(
                          fontSize: 10.5,
                          color: LiquidGlassTheme.accentRiverOlive,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Prominent 48px TEST RTH ROUTE Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: LiquidGlassButton(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    showDialog(
                      context: context,
                      builder: (_) => const RthRouteTestDialog(),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentCyanNav,
                  backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.18),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.alt_route_rounded, size: 18, color: LiquidGlassTheme.accentCyanNav),
                      SizedBox(width: 8),
                      Text(
                        'TEST RTH ROUTE (2-CLICK MAP)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: LiquidGlassTheme.accentCyanNav,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Map Visualization Layers Card
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('MAP VISUALIZATION LAYERS', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Water Quality Heatmap', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                subtitle: const Text('Radial turbidity color gradient', style: LiquidGlassTheme.body),
                value: mission.showHeatmap,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (val) => mission.toggleHeatmap(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('River Flow Vectors', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                subtitle: const Text('Directional current drift arrows', style: LiquidGlassTheme.body),
                value: mission.showFlowVectors,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (val) => mission.toggleFlowVectors(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Point of No Return (PNR) Ring', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                subtitle: Text(
                  'Dist to Home: ${boat.distanceToHomeMeters.toStringAsFixed(0)}m | Safe: ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)}m',
                  style: LiquidGlassTheme.telemetryReadout.copyWith(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5),
                ),
                value: mission.showPnrRing,
                activeColor: LiquidGlassTheme.accentRiverOlive,
                onChanged: (val) => mission.togglePnrRing(val),
              ),
              const SizedBox(height: 10),

              // Two-Color Route Progress Legend Chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Cleaned Path',
                      style: TextStyle(
                        color: Color(0xFF22C55E),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 12,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFACC15),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Remaining Route',
                      style: TextStyle(
                        color: Color(0xFFFACC15),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 10),
              const Text('MAP TILE STYLE', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: isSelected ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : LiquidGlassTheme.textSecondary,
              fontSize: 10.5,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // TAB 3: DATA TAB (Honest Telemetry, SQLite Logs, Network Hub)
  // ====================================================================
  Widget _buildDataTab(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 12 : 14,
        12,
        widget.compact ? 12 : 14,
        28,
      ),
      children: [
        if (!hasLive) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.12)),
            ),
            child: const Row(
              children: [
                Icon(Icons.wifi_off, size: 16, color: LiquidGlassTheme.textMuted),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Waiting for ESP32 WebSocket or Demo Mode',
                    style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],

        // 1. Live Boat Telemetry Table
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LIVE BOAT TELEMETRY', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 10),
              _metricRow('GPS Fix Status', hasLive ? (telemetry.gpsFix ? 'LOCKED (3D FIX)' : 'NO FIX') : 'NO LINK'),
              _metricRow('Coordinates', hasLive ? '${telemetry.lat.toStringAsFixed(5)}, ${telemetry.lng.toStringAsFixed(5)}' : '--, --'),
              _metricRow('Distance to Home', hasLive ? '${boat.distanceToHomeMeters.toStringAsFixed(1)} m' : '-- m'),
              _metricRow('IMU Heading (Yaw)', hasLive ? '${telemetry.yaw.toStringAsFixed(1)}°' : '--°'),
              _metricRow('GPS Ground Speed', hasLive ? '${telemetry.speed.toStringAsFixed(2)} m/s' : '-- m/s'),
              _metricRow('Turbidity Index', hasLive ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '-- NTU'),
              _metricRow('Battery Status', hasLive ? '${telemetry.batteryV.toStringAsFixed(2)}V (${telemetry.batteryPct.toStringAsFixed(0)}%) ~${telemetry.estimatedMinutesRemaining}m' : '--%'),
              _metricRow('BTS7960 Temp', hasLive ? '${telemetry.driverTemp.toStringAsFixed(1)}°C ${telemetry.thermalThrottle ? "(THROTTLED)" : ""}' : '--.-°C'),
              _metricRow('Conveyor & Lights', hasLive ? 'Conveyor: ${telemetry.conveyor == 1 ? "FWD" : (telemetry.conveyor == -1 ? "REV" : "STOP")} | Lights: ${telemetry.headlights ? "ON" : "OFF"}' : '--'),
              _metricRow('Drifting / Jam Clear', hasLive ? 'Drift: ${telemetry.drifting} | Jam: ${telemetry.jamClearing}' : '--'),
              _metricRow('RTH Sync & Stage', hasLive ? 'Seq #${telemetry.rthSeq} [${telemetry.rthStage}]' : '--'),
              _metricRow('Safety Limit', hasLive ? (telemetry.limitEnabled ? '${telemetry.maxDistM.toStringAsFixed(0)}m (${telemetry.limitTriggered ? "BREACHED" : "SAFE"})' : 'DISABLED') : '--'),
              _metricRow('Ping Latency', hasLive ? '${boat.latencyMs} ms' : '-- ms'),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 1.5 Vessel Specifications & Custom Swath Width
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('VESSEL CONFIGURATION', style: LiquidGlassTheme.sectionHeader),
                  InkWell(
                    onTap: () => _showBoatWidthDialog(context, mission),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.5), width: 0.8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit, size: 11, color: LiquidGlassTheme.accentRiverOlive),
                          SizedBox(width: 4),
                          Text(
                            'CHANGE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentRiverOlive),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _metricRow('Vessel Architecture', 'Twin-Hull Autonomous Catamaran'),
              _metricRow('Conveyor Swath Width', '${mission.boatWidthMeters.toStringAsFixed(2)} meters'),
              _metricRow('Lawnmower Row Spacing', '${mission.boatWidthMeters.toStringAsFixed(2)} meters'),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Local SQLite Database Card
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('LOCAL SQLITE LOGS', style: LiquidGlassTheme.sectionHeader),
                  Text(
                    '$_dbCount RECORDS',
                    style: LiquidGlassTheme.telemetryReadout.copyWith(
                      color: LiquidGlassTheme.accentRiverOlive,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: LiquidGlassButton(
                        onTap: () async {
                          try {
                            final path = await DatabaseService.instance.exportCsv();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('CSV saved to:\n$path')),
                              );
                            }
                            _refreshDbCount();
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Export failed: $e')),
                              );
                            }
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                        borderColor: LiquidGlassTheme.accentRiverOlive,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.download, size: 17, color: LiquidGlassTheme.accentRiverOlive),
                            SizedBox(width: 8),
                            Text('1-CLICK EXPORT CSV', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 44,
                    child: LiquidGlassButton(
                      onTap: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: const Color(0xFF181C20),
                            title: const Text('Clear All Logs?', style: TextStyle(color: Colors.white)),
                            content: const Text(
                              'This will delete all telemetry and drift vector records from the local SQLite database.',
                              style: TextStyle(color: Color(0xFF8E959E)),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD94444)),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await DatabaseService.instance.clearAllLogs();
                          _refreshDbCount();
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: const Color(0x28FF453A),
                      borderColor: const Color(0xFFFF453A).withOpacity(0.55),
                      child: const Text('CLEAR LOGS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFFF6961))),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Network & Security Card
        LiquidGlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('NETWORK & SECURITY HUB', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 10),
              _metricRow('SoftAP Host', '${boat.ws.host}:${boat.ws.port}'),
              _metricRow('AES-256-CBC', boat.isEncrypted ? 'ENABLED' : 'DISABLED'),
              _metricRow('Demo Mode', boat.isDemoMode ? 'ACTIVE' : 'OFF'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: LiquidGlassButton(
                  onTap: () => ConnectionModal.show(context),
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentCyanNav,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.wifi, size: 18, color: LiquidGlassTheme.accentCyanNav),
                      SizedBox(width: 8),
                      Text('OPEN WI-FI & CONNECTION HUB', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Software & Wireless Firmware Updates Card
        const FirmwareAndAppUpdateSection(),
      ],
    );
  }

  Widget _metricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: LiquidGlassTheme.body.copyWith(fontSize: 11)),
          Text(value, style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11)),
        ],
      ),
    );
  }

  void _showBoatWidthDialog(BuildContext context, MissionProvider mission) {
    final controller = TextEditingController(text: mission.boatWidthMeters.toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131922),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withOpacity(0.18)),
        ),
        title: const Row(
          children: [
            Icon(Icons.straighten_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 20),
            SizedBox(width: 8),
            Text(
              'CATAMARAN SWATH WIDTH',
              style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the physical width of your catamaran conveyor or collection swath. Lawnmower sweep tracks will automatically adjust to this spacing.',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
              decoration: InputDecoration(
                labelText: 'Boat Swath / Belt Width (Meters)',
                labelStyle: const TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 12),
                suffixText: 'm',
                suffixStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.white.withOpacity(0.2))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: LiquidGlassTheme.accentRiverOlive, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            const Text('QUICK PRESETS:', style: TextStyle(color: Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [0.50, 0.85, 1.00, 1.20, 1.50, 2.00].map((preset) {
                final isSelected = (mission.boatWidthMeters - preset).abs() < 0.01;
                return ChoiceChip(
                  label: Text('${preset.toStringAsFixed(2)}m', style: TextStyle(fontSize: 11, color: isSelected ? Colors.black : Colors.white)),
                  selected: isSelected,
                  selectedColor: LiquidGlassTheme.accentRiverOlive,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  onSelected: (_) {
                    controller.text = preset.toStringAsFixed(2);
                  },
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: LiquidGlassTheme.accentRiverOlive,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final val = double.tryParse(controller.text);
              if (val != null && val >= 0.2 && val <= 10.0) {
                mission.setBoatWidthMeters(val);
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Boat swath width updated to ${val.toStringAsFixed(2)}m')),
                );
              }
            },
            child: const Text('APPLY & RECALCULATE', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
