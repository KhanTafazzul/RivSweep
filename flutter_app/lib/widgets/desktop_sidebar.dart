import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/database_service.dart';
import 'connection_modal.dart';
import 'joystick_pad.dart';

class DesktopSidebar extends StatefulWidget {
  const DesktopSidebar({super.key});

  @override
  State<DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<DesktopSidebar> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _dbCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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

    return Container(
      width: 400,
      decoration: const BoxDecoration(
        color: Color(0xFF14171A),
        border: Border(left: BorderSide(color: Color(0xFF252B32), width: 1.5)),
      ),
      child: Column(
        children: [
          // Tab Bar Header with crisp matte style
          Container(
            height: 50,
            decoration: const BoxDecoration(
              color: Color(0xFF181C20),
              border: Border(bottom: BorderSide(color: Color(0xFF252B32), width: 1)),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF7FA688),
              indicatorWeight: 3.5,
              labelColor: const Color(0xFF7FA688),
              unselectedLabelColor: const Color(0xFF8E959E),
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.6),
              tabs: const [
                Tab(icon: Icon(Icons.gamepad, size: 18), text: 'DRIVE'),
                Tab(icon: Icon(Icons.alt_route, size: 18), text: 'MISSION'),
                Tab(icon: Icon(Icons.analytics_outlined, size: 18), text: 'DATA'),
              ],
            ),
          ),

          // Tab Views with consistent 14px vertical rhythm
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildDriveTab(boat),
                _buildMissionTab(boat, mission),
                _buildDataTab(boat, mission),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // TAB 1: DRIVE CONTROLS (Full-Height Tactile & Live Feedback)
  // ====================================================================
  Widget _buildDriveTab(BoatProvider boat) {
    final isAnchorActive = boat.telemetry.mode == 'ANCHOR';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Virtual Claymorphic Joystick
        Center(
          child: VirtualClaymorphicJoystick(
            size: 155,
            onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Live Motor PWM Readout & Dual Power Bars
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('LEFT MOTOR PWM', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10, fontWeight: FontWeight.bold)),
                  Text(
                    '${boat.leftMotorPwm}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: boat.leftMotorPwm != 0 ? const Color(0xFF69F0AE) : Colors.white70,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    '${boat.rightMotorPwm}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: boat.rightMotorPwm != 0 ? const Color(0xFF69F0AE) : Colors.white70,
                    ),
                  ),
                  const Text('RIGHT MOTOR PWM', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (boat.leftMotorPwm.abs() / 255.0).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: const Color(0xFF252B32),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          boat.leftMotorPwm < 0 ? const Color(0xFFFF5252) : const Color(0xFF7FA688),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (boat.rightMotorPwm.abs() / 255.0).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: const Color(0xFF252B32),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          boat.rightMotorPwm < 0 ? const Color(0xFFFF5252) : const Color(0xFF7FA688),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Max Speed Limiter Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('MAX SPEED LIMIT', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10, fontWeight: FontWeight.bold)),
                  Text(
                    '${(boat.speedLimit * 100).round()}%',
                    style: const TextStyle(color: Color(0xFF4DD0E1), fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'monospace'),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: Slider(
                  value: boat.speedLimit,
                  min: 0.40,
                  max: 1.00,
                  divisions: 6,
                  activeColor: const Color(0xFF4DD0E1),
                  inactiveColor: const Color(0xFF252B32),
                  onChanged: (val) => boat.setSpeedLimit(val),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Front Conveyor 3-State Segmented Control (Height: 48px)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'FRONT CONVEYOR (${context.watch<MissionProvider>().boatWidthMeters.toStringAsFixed(2)}m SWEEP)',
                    style: const TextStyle(color: Color(0xFF7FA688), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    boat.telemetry.conveyor == 1
                        ? 'FORWARD'
                        : (boat.telemetry.conveyor == -1 ? 'REVERSE' : 'STOPPED'),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: boat.telemetry.conveyor != 0 ? const Color(0xFF69F0AE) : const Color(0xFF8E959E),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    // REVERSE
                    Expanded(
                      child: InkWell(
                        onTap: () => boat.sendConveyor(-1),
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == -1 ? const Color(0xFFC62828) : const Color(0xFF14171A),
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                            border: Border.all(color: const Color(0xFF252B32)),
                          ),
                          alignment: Alignment.center,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.replay, size: 16, color: Colors.white),
                              SizedBox(width: 6),
                              Text('REVERSE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // STOP
                    Expanded(
                      child: InkWell(
                        onTap: () => boat.sendConveyor(0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == 0 ? const Color(0xFF37474F) : const Color(0xFF14171A),
                            border: const Border.symmetric(vertical: BorderSide.none, horizontal: BorderSide(color: Color(0xFF252B32))),
                          ),
                          alignment: Alignment.center,
                          child: const Text('STOP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                      ),
                    ),
                    // FORWARD
                    Expanded(
                      child: InkWell(
                        onTap: () => boat.sendConveyor(1),
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == 1 ? const Color(0xFF2E7D32) : const Color(0xFF14171A),
                            borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
                            border: Border.all(color: const Color(0xFF252B32)),
                          ),
                          alignment: Alignment.center,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.play_arrow, size: 16, color: Colors.white),
                              SizedBox(width: 6),
                              Text('FORWARD', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Motor Trim Balance Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('MOTOR TRIM CALIBRATION', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold)),
                  InkWell(
                    onTap: () => boat.resetTrim(),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF252B32),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('RESET', style: TextStyle(color: Color(0xFF7FA688), fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Text('L', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                  Expanded(
                    child: Slider(
                      value: boat.trimBalance,
                      min: -0.20,
                      max: 0.20,
                      divisions: 20,
                      activeColor: const Color(0xFF7FA688),
                      inactiveColor: const Color(0xFF252B32),
                      label: '${(boat.trimBalance * 100).round()}%',
                      onChanged: (val) => boat.setTrimBalance(val),
                    ),
                  ),
                  const Text('R', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                ],
              ),
              Center(
                child: Text(
                  'Left Multiplier: ${boat.trimLeftMultiplier.toStringAsFixed(2)} | Right: ${boat.trimRightMultiplier.toStringAsFixed(2)}',
                  style: const TextStyle(color: Color(0xFF8E959E), fontSize: 10.5, fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Quick Hold Actions (Height: 50px tactile buttons)
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isAnchorActive ? const Color(0xFFFFB74D) : const Color(0xFF181C20),
                    foregroundColor: isAnchorActive ? Colors.black : const Color(0xFFFFB74D),
                    side: const BorderSide(color: Color(0xFFFFB74D), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => boat.toggleAnchor(),
                  icon: const Icon(Icons.anchor, size: 18),
                  label: Text(
                    isAnchorActive ? 'ANCHOR ACTIVE' : 'ANCHOR HOLD',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF181C20),
                    foregroundColor: const Color(0xFF4DD0E1),
                    side: const BorderSide(color: Color(0xFF4DD0E1), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    final pos = LatLng(boat.telemetry.lat, boat.telemetry.lng);
                    boat.setHome(pos);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Home Dock saved at Lat: ${pos.latitude.toStringAsFixed(5)}, Lng: ${pos.longitude.toStringAsFixed(5)}'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.home_work_outlined, size: 18),
                  label: const Text('SET HOME AT BOAT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF81D4FA),
              side: const BorderSide(color: Color(0xFF0288D1), width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              boat.setHomeAtDevice();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Home Dock set to your current device location.')),
              );
            },
            icon: const Icon(Icons.my_location, size: 18),
            label: const Text('SET HOME AT OPERATOR DEVICE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
          ),
        ),
      ],
    );
  }

  // ====================================================================
  // TAB 2: MISSION & AUTONOMY (Complete Lifecycle Controls)
  // ====================================================================
  Widget _buildMissionTab(BoatProvider boat, MissionProvider mission) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Tap-to-Navigate Card with Explicit Toggle
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: mission.interactionMode == MapInteractionMode.tapToNavigate
                  ? const Color(0xFFFFB74D)
                  : const Color(0xFF252B32),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.touch_app, color: Color(0xFFFFB74D), size: 18),
                      SizedBox(width: 8),
                      Text('TAP-TO-NAVIGATE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                  Switch(
                    value: mission.interactionMode == MapInteractionMode.tapToNavigate,
                    activeColor: const Color(0xFFFFB74D),
                    onChanged: (val) {
                      mission.setInteractionMode(val ? MapInteractionMode.tapToNavigate : MapInteractionMode.none);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'When active, tap anywhere on the river map to send instant GOTO waypoint.',
                style: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
              ),
              if (mission.tapWaypoint != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14171A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Target: ${mission.tapWaypoint!.latitude.toStringAsFixed(5)}, ${mission.tapWaypoint!.longitude.toStringAsFixed(5)}',
                        style: const TextStyle(color: Color(0xFFFFB74D), fontSize: 11, fontFamily: 'monospace'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 16, color: Colors.white70),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => mission.clearTapWaypoint(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF5252),
                      side: const BorderSide(color: Color(0xFFFF5252)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      mission.clearTapWaypoint();
                      boat.setMode('MANUAL');
                    },
                    icon: const Icon(Icons.cancel, size: 16),
                    label: const Text('CANCEL ACTIVE WAYPOINT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Lawnmower Grid Sweep Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: mission.interactionMode == MapInteractionMode.drawGridPolygon
                  ? const Color(0xFF7FA688)
                  : const Color(0xFF252B32),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('LAWNMOWER GRID SWEEP', style: TextStyle(color: Color(0xFF7FA688), fontWeight: FontWeight.bold, fontSize: 12)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF252B32),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      mission.lawnmowerWaypoints.isEmpty
                          ? 'NO ZONE'
                          : (mission.missionStatus == MissionStatus.running
                              ? 'WP ${mission.currentWaypointIndex + 1}/${mission.lawnmowerWaypoints.length}'
                              : '${mission.lawnmowerWaypoints.length} WP READY'),
                      style: const TextStyle(color: Color(0xFF4DD0E1), fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Computes parallel ${context.watch<MissionProvider>().boatWidthMeters.toStringAsFixed(2)}m zig-zag tracks inside polygon. Dispatches 1 coordinate at a time to ESP32.',
                style: const TextStyle(color: Color(0xFF8E959E), fontSize: 11),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: mission.interactionMode == MapInteractionMode.drawGridPolygon
                              ? const Color(0xFF7FA688)
                              : const Color(0xFF252B32),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          mission.setInteractionMode(
                            mission.interactionMode == MapInteractionMode.drawGridPolygon
                                ? MapInteractionMode.none
                                : MapInteractionMode.drawGridPolygon,
                          );
                        },
                        icon: const Icon(Icons.draw, size: 18),
                        label: Text(
                          mission.interactionMode == MapInteractionMode.drawGridPolygon ? 'DRAWING ZONE...' : 'DRAW CLEANING ZONE',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                  if (mission.gridPolygon.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFFF5252)),
                      onPressed: () => mission.clearGrid(),
                    ),
                  ],
                ],
              ),
              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: (mission.currentWaypointIndex / mission.lawnmowerWaypoints.length).clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: const Color(0xFF252B32),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF7FA688)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (mission.missionStatus != MissionStatus.running)
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => mission.startMission(boat),
                            icon: const Icon(Icons.play_arrow, size: 20),
                            label: const Text('START GRID SWEEP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ),
                      )
                    else ...[
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE65100),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => mission.pauseMission(boat),
                            icon: const Icon(Icons.pause, size: 18),
                            label: const Text('PAUSE', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD94444),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => mission.cancelMission(boat),
                            icon: const Icon(Icons.stop, size: 18),
                            label: const Text('ABORT', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Virtual Geofence Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                  ? const Color(0xFFFF5252)
                  : const Color(0xFF252B32),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('VIRTUAL GEOFENCE (TETHER)', style: TextStyle(color: Color(0xFFFF5252), fontWeight: FontWeight.bold, fontSize: 12)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF252B32),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      mission.geofencePolygon.isEmpty
                          ? 'OFF'
                          : (mission.geofenceBreached
                              ? 'BREACHED!'
                              : (mission.geofenceArmed ? 'ARMED • ${mission.geofencePolygon.length} PTS' : 'DISARMED')),
                      style: TextStyle(
                        color: mission.geofenceBreached ? const Color(0xFFFF5252) : const Color(0xFF69F0AE),
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Ray-Casting Point-in-Polygon check. Triggers automatic emergency RTH if the boat drifts outside.',
                style: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                              ? const Color(0xFFFF5252)
                              : Colors.white,
                          side: const BorderSide(color: Color(0xFF252B32)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          mission.setInteractionMode(
                            mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                                ? MapInteractionMode.none
                                : MapInteractionMode.drawGeofencePolygon,
                          );
                        },
                        icon: const Icon(Icons.security, size: 18),
                        label: Text(
                          mission.interactionMode == MapInteractionMode.drawGeofencePolygon ? 'DRAWING...' : 'DRAW GEOFENCE',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                  if (mission.geofencePolygon.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFFF5252)),
                      onPressed: () => mission.clearGeofence(),
                    ),
                  ],
                ],
              ),
              if (mission.geofencePolygon.isNotEmpty) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Arm Active Geofence Alert', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: mission.geofenceArmed,
                  activeColor: const Color(0xFFFF5252),
                  onChanged: (val) => mission.toggleGeofenceArmed(val),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Map Visualization Layers
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('MAP VISUALIZATION LAYERS', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Water Quality Heatmap', style: TextStyle(color: Colors.white, fontSize: 12)),
                subtitle: const Text('Color-coded radial turbidity history', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10)),
                value: mission.showHeatmap,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.toggleHeatmap(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('River Flow Vectors', style: TextStyle(color: Colors.white, fontSize: 12)),
                subtitle: const Text('Anchor current drift speed and bearing', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10)),
                value: mission.showFlowVectors,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.toggleFlowVectors(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Point of No Return Safety Ring', style: TextStyle(color: Colors.white, fontSize: 12)),
                subtitle: Text(
                  'Dist to Home: ${boat.distanceToHomeMeters.toStringAsFixed(0)}m | Est. Safe Range: ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)}m',
                  style: const TextStyle(color: Color(0xFF4DD0E1), fontSize: 10, fontFamily: 'monospace'),
                ),
                value: mission.showPnrRing,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.togglePnrRing(val),
              ),
              const SizedBox(height: 12),
              const Divider(color: Color(0xFF252B32), height: 1),
              const SizedBox(height: 12),
              const Text('MAP TILE STYLE', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold)),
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
        const SizedBox(height: 14),

        // 5. Reverse Water Route Adaptive Sync Status
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.alt_route, color: Color(0xFF4DD0E1), size: 18),
                      SizedBox(width: 8),
                      Text('REVERSE ROUTE SYNC', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF252B32),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${mission.computedReverseRoute.length} WPs',
                      style: const TextStyle(color: Color(0xFF4DD0E1), fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Adaptive 10s water router with 2-stage recovery (30s breadcrumbs bridge + synced river route).',
                style: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF14171A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF252B32)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.sync, size: 14, color: Color(0xFF7FA688)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        mission.rthSyncStatus,
                        style: const TextStyle(color: Color(0xFF7FA688), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4DD0E1),
                    side: const BorderSide(color: Color(0xFF252B32)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    mission.forceSyncRthRoute(boat);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('RTH reverse water route recomputed & synced to ESP32.')),
                    );
                  },
                  icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                  label: const Text('FORCE RTH ROUTE SYNC', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ====================================================================
  // TAB 3: DATA & SETTINGS (Tabular Monospace Metrics & Reliable Export)
  // ====================================================================
  Widget _buildDataTab(BoatProvider boat, MissionProvider mission) {
    final telemetry = boat.telemetry;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Offline / Waiting Warning Pill
        if (!boat.hasLiveFeed) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF262C33),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF3E4752)),
            ),
            child: const Row(
              children: [
                Icon(Icons.wifi_off, size: 16, color: Color(0xFF8E959E)),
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

        // 1. Live Boat Telemetry (2-column monospace table)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LIVE BOAT TELEMETRY', style: TextStyle(color: Color(0xFF7FA688), fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 12),
              _metricRow('GPS Fix Status', boat.hasLiveFeed ? (telemetry.gpsFix ? 'LOCKED (3D FIX)' : 'NO FIX') : 'NO LINK'),
              _metricRow('Coordinates', boat.hasLiveFeed ? '${telemetry.lat.toStringAsFixed(5)}, ${telemetry.lng.toStringAsFixed(5)}' : '--, --'),
              _metricRow('Distance to Home', boat.hasLiveFeed ? '${boat.distanceToHomeMeters.toStringAsFixed(1)} m' : '-- m'),
              _metricRow('IMU Heading (Yaw)', boat.hasLiveFeed ? '${telemetry.yaw.toStringAsFixed(1)}°' : '--°'),
              _metricRow('GPS Ground Speed', boat.hasLiveFeed ? '${telemetry.speed.toStringAsFixed(2)} m/s' : '-- m/s'),
              _metricRow('Turbidity Index', boat.hasLiveFeed ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '-- NTU'),
              _metricRow('Battery Status', boat.hasLiveFeed ? '${telemetry.batteryV.toStringAsFixed(2)}V (${telemetry.batteryPct.toStringAsFixed(0)}%) ~${telemetry.estimatedMinutesRemaining}m' : '--%'),
              _metricRow('BTS7960 Temp', boat.hasLiveFeed ? '${telemetry.driverTemp.toStringAsFixed(1)}°C ${telemetry.thermalThrottle ? "(THROTTLED)" : ""}' : '--.-°C'),
              _metricRow('Conveyor & Lights', boat.hasLiveFeed ? 'Conveyor: ${telemetry.conveyor} | Lights: ${telemetry.headlights ? "ON" : "OFF"}' : '--'),
              _metricRow('Drifting / Jam Clear', boat.hasLiveFeed ? 'Drift: ${telemetry.drifting} | Jam: ${telemetry.jamClearing}' : '--'),
              _metricRow('RTH Sync & Stage', boat.hasLiveFeed ? 'Seq #${telemetry.rthSeq} [${telemetry.rthStage}]' : '--'),
              _metricRow('Safety Limit', boat.hasLiveFeed ? (telemetry.limitEnabled ? '${telemetry.maxDistM.toStringAsFixed(0)}m (${telemetry.limitTriggered ? "BREACHED" : "SAFE"})' : 'DISABLED') : '--'),
              _metricRow('Ping Latency', boat.hasLiveFeed ? '${boat.latencyMs} ms' : '-- ms'),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Local SQLite Database Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('LOCAL SQLITE LOGS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                  Text('$_dbCount RECORDS', style: const TextStyle(color: Color(0xFF7FA688), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF7FA688),
                          foregroundColor: const Color(0xFF101316),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () async {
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
                        icon: const Icon(Icons.download, size: 18),
                        label: const Text('EXPORT CSV', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFF5252),
                        side: const BorderSide(color: Color(0xFFFF5252)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: const Color(0xFF181C20),
                            title: const Text('Clear All Logs?', style: TextStyle(color: Colors.white)),
                            content: const Text('This will delete all telemetry and drift vector records from the local SQLite database.', style: TextStyle(color: Color(0xFF8E959E))),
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
                      child: const Text('CLEAR LOGS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Network & Security Quick Access
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF181C20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('NETWORK & SECURITY HUB', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 10),
              _metricRow('SoftAP IP', '${boat.ws.host}:${boat.ws.port}'),
              _metricRow('AES-256-CBC', boat.isEncrypted ? 'ENABLED' : 'DISABLED'),
              _metricRow('Demo Mode', boat.isDemoMode ? 'ACTIVE' : 'OFF'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E2822),
                    foregroundColor: const Color(0xFF7FA688),
                    side: const BorderSide(color: Color(0xFF7FA688)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => ConnectionModal.show(context),
                  icon: const Icon(Icons.wifi, size: 18),
                  label: const Text('OPEN CONNECTION & WI-FI HUB', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mapStyleChip(MissionProvider mission, MapStyleMode mode, String label, IconData icon) {
    final isSelected = mission.mapStyleMode == mode;
    return InkWell(
      onTap: () => mission.setMapStyleMode(mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2E3B32) : const Color(0xFF14171A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF7FA688) : const Color(0xFF252B32),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSelected ? const Color(0xFF7FA688) : const Color(0xFF8E959E)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF8E959E),
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF8E959E), fontSize: 11)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}
