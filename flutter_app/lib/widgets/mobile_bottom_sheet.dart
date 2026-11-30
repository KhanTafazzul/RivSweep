import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/database_service.dart';
import 'connection_modal.dart';

class MobileBottomSheet extends StatelessWidget {
  const MobileBottomSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();

    return DraggableScrollableSheet(
      initialChildSize: 0.12,
      minChildSize: 0.08,
      maxChildSize: 0.85,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF14171A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(color: Colors.black87, blurRadius: 20, offset: Offset(0, -6)),
            ],
            border: Border(top: BorderSide(color: Color(0xFF252B32), width: 1.5)),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            children: [
              // Grab Handle
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3E4752),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'CONTROL PANEL & MISSION TOOLS',
                    style: TextStyle(
                      color: Color(0xFF7FA688),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ConnectionModal.show(context);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181C20),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF7FA688)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.wifi, size: 14, color: Color(0xFF7FA688)),
                          SizedBox(width: 6),
                          Text('WI-FI HUB', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // Front Conveyor 3-State Segmented Control (52px height)
              Text(
                'FRONT CONVEYOR (${context.watch<MissionProvider>().boatWidthMeters.toStringAsFixed(2)}m SWEEP)',
                style: const TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          boat.sendConveyor(-1);
                        },
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == -1 ? const Color(0xFFC62828) : const Color(0xFF181C20),
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                            border: Border.all(color: const Color(0xFF252B32)),
                          ),
                          alignment: Alignment.center,
                          child: const Text('REVERSE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          boat.sendConveyor(0);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == 0 ? const Color(0xFF37474F) : const Color(0xFF181C20),
                            border: const Border.symmetric(vertical: BorderSide.none, horizontal: BorderSide(color: Color(0xFF252B32))),
                          ),
                          alignment: Alignment.center,
                          child: const Text('STOP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          boat.sendConveyor(1);
                        },
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: boat.telemetry.conveyor == 1 ? const Color(0xFF2E7D32) : const Color(0xFF181C20),
                            borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
                            border: Border.all(color: const Color(0xFF252B32)),
                          ),
                          alignment: Alignment.center,
                          child: const Text('FORWARD', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // Autonomy Tools Buttons (52px height)
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mission.interactionMode == MapInteractionMode.tapToNavigate
                              ? const Color(0xFFFFB74D)
                              : Colors.white,
                          side: BorderSide(
                            color: mission.interactionMode == MapInteractionMode.tapToNavigate
                                ? const Color(0xFFFFB74D)
                                : const Color(0xFF252B32),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          mission.setInteractionMode(
                            mission.interactionMode == MapInteractionMode.tapToNavigate
                                ? MapInteractionMode.none
                                : MapInteractionMode.tapToNavigate,
                          );
                        },
                        icon: const Icon(Icons.touch_app, size: 18),
                        label: const Text('TAP GOTO', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mission.interactionMode == MapInteractionMode.drawGridPolygon
                              ? const Color(0xFF69F0AE)
                              : Colors.white,
                          side: BorderSide(
                            color: mission.interactionMode == MapInteractionMode.drawGridPolygon
                                ? const Color(0xFF69F0AE)
                                : const Color(0xFF252B32),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          mission.setInteractionMode(
                            mission.interactionMode == MapInteractionMode.drawGridPolygon
                                ? MapInteractionMode.none
                                : MapInteractionMode.drawGridPolygon,
                          );
                        },
                        icon: const Icon(Icons.grid_on, size: 18),
                        label: const Text('GRID SWEEP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                              ? const Color(0xFFFF5252)
                              : Colors.white,
                          side: BorderSide(
                            color: mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                                ? const Color(0xFFFF5252)
                                : const Color(0xFF252B32),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          mission.setInteractionMode(
                            mission.interactionMode == MapInteractionMode.drawGeofencePolygon
                                ? MapInteractionMode.none
                                : MapInteractionMode.drawGeofencePolygon,
                          );
                        },
                        icon: const Icon(Icons.security, size: 18),
                        label: const Text('GEOFENCE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ],
              ),

              // Lawnmower Grid Controls if waypoints exist
              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 14),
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
                          Text(
                            'Sweep: WP ${mission.currentWaypointIndex + 1} / ${mission.lawnmowerWaypoints.length}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Color(0xFFFF5252), size: 20),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              mission.clearGrid();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: (mission.currentWaypointIndex / mission.lawnmowerWaypoints.length).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: const Color(0xFF252B32),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF7FA688)),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (mission.missionStatus != MissionStatus.running)
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2E7D32),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    mission.startMission(boat);
                                  },
                                  icon: const Icon(Icons.play_arrow, size: 20),
                                  label: const Text('START SWEEP', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            )
                          else ...[
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFE65100),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    mission.pauseMission(boat);
                                  },
                                  icon: const Icon(Icons.pause, size: 18),
                                  label: const Text('PAUSE', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFD94444),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    mission.cancelMission(boat);
                                  },
                                  icon: const Icon(Icons.stop, size: 18),
                                  label: const Text('ABORT', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const Divider(color: Color(0xFF252B32), height: 26),

              // Motor Trim Balance Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('MOTOR TRIM', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      boat.resetTrim();
                    },
                    child: const Text('RESET', style: TextStyle(color: Color(0xFF7FA688), fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              Slider(
                value: boat.trimBalance,
                min: -0.20,
                max: 0.20,
                divisions: 20,
                activeColor: const Color(0xFF7FA688),
                inactiveColor: const Color(0xFF252B32),
                label: '${(boat.trimBalance * 100).round()}%',
                onChanged: (val) => boat.setTrimBalance(val),
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // Quick Actions: Save Home
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4DD0E1),
                    side: const BorderSide(color: Color(0xFF4DD0E1), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final pos = LatLng(boat.telemetry.lat, boat.telemetry.lng);
                    boat.setHome(pos);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Home Dock saved at ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}')),
                    );
                  },
                  icon: const Icon(Icons.home_work_outlined, size: 20),
                  label: const Text('SET HOME DOCK TO BOAT GPS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF81D4FA),
                    side: const BorderSide(color: Color(0xFF0288D1), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    boat.setHomeAtDevice();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Home Dock set to your current device location.')),
                    );
                  },
                  icon: const Icon(Icons.my_location, size: 20),
                  label: const Text('SET HOME AT OPERATOR DEVICE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // Reverse Water Route Sync Status Card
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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14171A),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.sync, size: 14, color: Color(0xFF7FA688)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              mission.rthSyncStatus,
                              style: const TextStyle(color: Color(0xFF7FA688), fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4DD0E1),
                          side: const BorderSide(color: Color(0xFF252B32)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          mission.forceSyncRthRoute(boat);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('RTH reverse route recomputed & synced to ESP32.')),
                          );
                        },
                        icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                        label: const Text('FORCE RTH ROUTE SYNC', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // Map Layers Switches
              const Text('MAP LAYERS & TILE STYLE', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildMapChip(mission, MapStyleMode.darkTrueColor, 'TRUE DARK', Icons.nightlight_round),
                  _buildMapChip(mission, MapStyleMode.darkInverted, 'CLASSIC DARK', Icons.invert_colors),
                  _buildMapChip(mission, MapStyleMode.lightDaylight, 'DAYLIGHT', Icons.wb_sunny_outlined),
                  _buildMapChip(mission, MapStyleMode.satellite, 'SATELLITE', Icons.satellite_alt_outlined),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Water Quality Heatmap', style: TextStyle(color: Colors.white, fontSize: 12)),
                value: mission.showHeatmap,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.toggleHeatmap(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('River Flow Vectors', style: TextStyle(color: Colors.white, fontSize: 12)),
                value: mission.showFlowVectors,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.toggleFlowVectors(val),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Point of No Return Safety Ring', style: TextStyle(color: Colors.white, fontSize: 12)),
                subtitle: Text(
                  'Dist to Home: ${boat.distanceToHomeMeters.toStringAsFixed(0)}m | Safe Range: ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)}m',
                  style: const TextStyle(color: Color(0xFF4DD0E1), fontSize: 10, fontFamily: 'monospace'),
                ),
                value: mission.showPnrRing,
                activeColor: const Color(0xFF7FA688),
                onChanged: (val) => mission.togglePnrRing(val),
              ),
              const Divider(color: Color(0xFF252B32), height: 26),

              // 1-Click CSV Export (52px height)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7FA688),
                    foregroundColor: const Color(0xFF101316),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    try {
                      final path = await DatabaseService.instance.exportCsv();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('CSV saved to:\n$path')),
                      );
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Export failed: $e')),
                      );
                    }
                  },
                  icon: const Icon(Icons.download, size: 20),
                  label: const Text('1-CLICK EXPORT CSV LOGS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMapChip(MissionProvider mission, MapStyleMode mode, String label, IconData icon) {
    final isSelected = mission.mapStyleMode == mode;
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        mission.setMapStyleMode(mode);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2E3B32) : const Color(0xFF181C20),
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
}
