import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/demo_service.dart';
import '../services/river_router_service.dart';
import 'liquid_glass.dart';

class RthRouteTestDialog extends StatefulWidget {
  const RthRouteTestDialog({super.key});

  @override
  State<RthRouteTestDialog> createState() => _RthRouteTestDialogState();
}

class _RthRouteTestDialogState extends State<RthRouteTestDialog> {
  final MapController _mapController = MapController();
  LatLng? _homePoint;
  LatLng? _boatPoint;
  List<LatLng> _routePoints = [];
  bool _isJsonExpanded = false;

  void _handleMapTap(LatLng point, MissionProvider mission) {
    setState(() {
      if (_homePoint == null) {
        // Step 1: Set Starting Point (Home)
        _homePoint = point;
        _boatPoint = null;
        _routePoints = [];
      } else if (_boatPoint == null) {
        // Step 2: Set Boat Position & Generate Shortest Water Route
        _boatPoint = point;
        _routePoints = RiverRouterService.computeWaterRoute(
          startBoat: _boatPoint!,
          targetHome: _homePoint!,
          waterBreadcrumbs: mission.waterBreadcrumbs,
          safePolygon: mission.geofencePolygon.length >= 3 ? mission.geofencePolygon : null,
        );
      } else {
        // Step 3 (or 3rd tap): Reset and start fresh
        _homePoint = point;
        _boatPoint = null;
        _routePoints = [];
      }
    });
  }

  void _resetPoints() {
    setState(() {
      _homePoint = null;
      _boatPoint = null;
      _routePoints = [];
    });
  }

  double _computeTotalDistance() {
    if (_routePoints.length < 2) return 0.0;
    double total = 0.0;
    for (int i = 0; i < _routePoints.length - 1; i++) {
      total += RiverRouterService.haversineMeters(_routePoints[i], _routePoints[i + 1]);
    }
    return total;
  }

  String _generateJsonPayload(int seq) {
    final esp32Pts = RiverRouterService.clampForEsp32(_routePoints, maxPoints: RiverRouterService.kMaxRoutePoints);
    final pts = esp32Pts.map((p) => [
      double.parse(p.latitude.toStringAsFixed(6)),
      double.parse(p.longitude.toStringAsFixed(6)),
    ]).toList();

    return const JsonEncoder.withIndent('  ').convert({
      'cmd': 'sync_rth_route',
      'seq': seq,
      'pts': pts,
    });
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final screenSize = MediaQuery.of(context).size;
    final isDesktopOrTablet = screenSize.width >= 720;

    final initialCenter = _homePoint ??
        _boatPoint ??
        (boat.hasLiveFeed ? LatLng(boat.telemetry.lat, boat.telemetry.lng) : kDefaultRiverCenter);

    final totalDist = _computeTotalDistance();
    final jsonString = _generateJsonPayload(mission.rthSeq + 1);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isDesktopOrTablet ? 32 : 12,
        vertical: isDesktopOrTablet ? 24 : 16,
      ),
      child: LiquidGlassContainer(
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Top Header: Title, Reset Points & Close Button
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: LiquidGlassTheme.accentCyanNav.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LiquidGlassTheme.accentCyanNav.withOpacity(0.5)),
                  ),
                  child: const Icon(Icons.alt_route_rounded, color: LiquidGlassTheme.accentCyanNav, size: 20),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('2-CLICK RTH ROUTE TESTER', style: LiquidGlassTheme.appTitle),
                    Text(
                      'Tap twice on the river to generate & simulate ESP32 curved return routes',
                      style: LiquidGlassTheme.body,
                    ),
                  ],
                ),
                const Spacer(),
                if (_homePoint != null || _boatPoint != null) ...[
                  LiquidGlassButton(
                    onTap: _resetPoints,
                    borderRadius: BorderRadius.circular(12),
                    borderColor: Colors.white24,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: const Row(
                      children: [
                        Icon(Icons.refresh_rounded, size: 15, color: LiquidGlassTheme.accentAmberWarn),
                        SizedBox(width: 6),
                        Text('RESET POINTS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentAmberWarn)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: LiquidGlassTheme.textSecondary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Step Indicator Banner
            _buildStepBanner(),
            const SizedBox(height: 12),

            // Main Body: Responsive Map (Left) + ESP32 Payload Inspector (Right)
            Expanded(
              child: isDesktopOrTablet
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left: Test Map (62% width)
                        Expanded(
                          flex: 62,
                          child: _buildMapCanvas(mission, initialCenter),
                        ),
                        const SizedBox(width: 14),

                        // Right: ESP32 Payload Panel (38% width)
                        Expanded(
                          flex: 38,
                          child: _buildPayloadPanel(boat, mission, totalDist, jsonString),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        // Mobile: Map on Top (52% height)
                        Expanded(
                          flex: 52,
                          child: _buildMapCanvas(mission, initialCenter),
                        ),
                        const SizedBox(height: 10),

                        // Mobile: Payload on Bottom (48% height)
                        Expanded(
                          flex: 48,
                          child: _buildPayloadPanel(boat, mission, totalDist, jsonString),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepBanner() {
    String stepText;
    Color stepColor;
    IconData stepIcon;

    if (_homePoint == null) {
      stepText = 'STEP 1: Tap anywhere on the river to set the STARTING (HOME) point';
      stepColor = LiquidGlassTheme.accentCyanNav;
      stepIcon = Icons.home_work_rounded;
    } else if (_boatPoint == null) {
      stepText = 'STEP 2: Tap a second spot on the river to set the BOAT position & generate route';
      stepColor = LiquidGlassTheme.accentAmberWarn;
      stepIcon = Icons.directions_boat_rounded;
    } else {
      stepText = 'ROUTE GENERATED: Tap "SIMULATE ON MAIN MAP" or "SEND TO ESP32"';
      stepColor = LiquidGlassTheme.accentRiverOlive;
      stepIcon = Icons.check_circle_outline_rounded;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: stepColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: stepColor.withOpacity(0.4), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(stepIcon, size: 18, color: stepColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              stepText,
              style: TextStyle(
                color: stepColor,
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCanvas(MissionProvider mission, LatLng center) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 18.0,
              maxZoom: 20.0,
              minZoom: 6.0,
              onTap: (tapPosition, point) => _handleMapTap(point, mission),
            ),
            children: [
              // True color dark map tiles
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.falix.river_boat_controller',
              ),

              // River route polyline
              if (_routePoints.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePoints,
                      strokeWidth: 4.5,
                      color: LiquidGlassTheme.accentCyanNav,
                    ),
                  ],
                ),

              // Markers layer: Home, Boat, and intermediate Waypoints
              MarkerLayer(
                markers: [
                  // Starting Home Marker
                  if (_homePoint != null)
                    Marker(
                      point: _homePoint!,
                      width: 110,
                      height: 40,
                      child: _markerPill(
                        'START (HOME)',
                        Icons.home_work_rounded,
                        LiquidGlassTheme.accentCyanNav,
                      ),
                    ),

                  // Boat Marker
                  if (_boatPoint != null)
                    Marker(
                      point: _boatPoint!,
                      width: 95,
                      height: 40,
                      child: _markerPill(
                        'BOAT',
                        Icons.directions_boat_rounded,
                        LiquidGlassTheme.accentAmberWarn,
                      ),
                    ),

                  // Intermediate numbered waypoint badges
                  if (_routePoints.length > 2)
                    for (int i = 1; i < _routePoints.length - 1; i++)
                      Marker(
                        point: _routePoints[i],
                        width: 32,
                        height: 32,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF14181D),
                            shape: BoxShape.circle,
                            border: Border.all(color: LiquidGlassTheme.accentCyanNav, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 2)),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$i',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ],
          ),

          // Floating Map Hint
          Positioned(
            left: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Interactive: Tap map to place / adjust points',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _markerPill(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF14181D),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10.5),
          ),
        ],
      ),
    );
  }

  Widget _buildPayloadPanel(
    BoatProvider boat,
    MissionProvider mission,
    double totalDist,
    String jsonString,
  ) {
    return LiquidGlassContainer(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Readout
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('ESP32 ROUTE PAYLOAD', style: LiquidGlassTheme.sectionHeader),
              Text(
                '${_routePoints.length} WPs • ${totalDist.toStringAsFixed(1)}m',
                style: LiquidGlassTheme.telemetryReadout.copyWith(
                  color: LiquidGlassTheme.accentRiverOlive,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Scrollable Waypoints List
          Expanded(
            child: _routePoints.isEmpty
                ? Center(
                    child: Text(
                      'Tap twice on map to generate route coordinates.',
                      style: LiquidGlassTheme.body.copyWith(color: LiquidGlassTheme.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: _routePoints.length,
                    itemBuilder: (context, idx) {
                      final pt = _routePoints[idx];
                      final isFirst = idx == 0;
                      final isLast = idx == _routePoints.length - 1;
                      final label = isFirst ? 'BOAT (START)' : (isLast ? 'HOME (END)' : 'WP $idx');
                      final color = isFirst
                          ? LiquidGlassTheme.accentAmberWarn
                          : (isLast ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textSecondary);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white.withOpacity(0.06)),
                        ),
                        child: Row(
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${pt.latitude.toStringAsFixed(6)}, ${pt.longitude.toStringAsFixed(6)}',
                              style: LiquidGlassTheme.telemetryReadout.copyWith(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 10),

          // Collapsible JSON Preview Toggle
          GestureDetector(
            onTap: () => setState(() => _isJsonExpanded = !_isJsonExpanded),
            child: Row(
              children: [
                Icon(
                  _isJsonExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: LiquidGlassTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  _isJsonExpanded ? 'HIDE JSON COMMAND' : 'VIEW JSON PAYLOAD',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: LiquidGlassTheme.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          if (_isJsonExpanded) ...[
            const SizedBox(height: 6),
            Container(
              height: 80,
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  jsonString,
                  style: const TextStyle(
                    color: LiquidGlassTheme.accentRiverOlive,
                    fontFamily: 'monospace',
                    fontSize: 10,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Action Buttons: SEND TO ESP32 & SIMULATE ON MAIN MAP
          Row(
            children: [
              // 1. Send to ESP32
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: LiquidGlassButton(
                    onTap: _routePoints.length >= 2
                        ? () {
                            HapticFeedback.mediumImpact();
                            final esp32Route = RiverRouterService.clampForEsp32(
                              _routePoints,
                              maxPoints: RiverRouterService.kMaxRoutePoints,
                            );
                            boat.syncRthRoute(mission.rthSeq + 1, esp32Route);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Sent ${esp32Route.length} river waypoints to ESP32 (${_routePoints.length} dense path points).'),
                                backgroundColor: const Color(0xFF14181D),
                              ),
                            );
                          }
                        : null,
                    borderRadius: BorderRadius.circular(12),
                    borderColor: _routePoints.length >= 2 ? LiquidGlassTheme.accentCyanNav : Colors.white12,
                    backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.18),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.send_rounded, size: 16, color: LiquidGlassTheme.accentCyanNav),
                        SizedBox(width: 6),
                        Text(
                          'SEND TO ESP32',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: LiquidGlassTheme.accentCyanNav,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 2. Simulate on Main Map
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: LiquidGlassButton(
                    onTap: _routePoints.length >= 2
                        ? () {
                            HapticFeedback.heavyImpact();
                            // Load exact route to main map & trigger live demo simulation
                            boat.setHome(_homePoint!);
                            mission.setComputedReverseRoute(_routePoints);
                            if (!boat.isDemoMode) {
                              boat.toggleDemoMode(true);
                            }
                            boat.demo.simulateAlongRoute(_routePoints);
                            boat.setMode('RTH');
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Simulating RTH route with live Green/Yellow progress on main map.'),
                                backgroundColor: Color(0xFF14181D),
                              ),
                            );
                          }
                        : null,
                    borderRadius: BorderRadius.circular(12),
                    borderColor: _routePoints.length >= 2 ? LiquidGlassTheme.accentRiverOlive : Colors.white12,
                    backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.play_arrow_rounded, size: 18, color: LiquidGlassTheme.accentRiverOlive),
                        SizedBox(width: 5),
                        Text(
                          'SIMULATE ON MAP',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: LiquidGlassTheme.accentRiverOlive,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
