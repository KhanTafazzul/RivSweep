import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/demo_service.dart';
import '../services/device_location_service.dart';
import '../services/river_router_service.dart';
import 'liquid_glass.dart';

class RiverMapView extends StatefulWidget {
  final double rightClusterInset;
  final double bottomClusterInset;

  const RiverMapView({
    super.key,
    this.rightClusterInset = 16.0,
    this.bottomClusterInset = 16.0,
  });

  @override
  State<RiverMapView> createState() => _RiverMapViewState();
}

class _RiverMapViewState extends State<RiverMapView> {
  final MapController _mapController = MapController();
  LatLng? _lastCenteredBoatPos;
  Timer? _hazardTimer;
  bool _hazardBlink = false;
  bool _isMapReady = false;
  StreamSubscription? _deviceLocationSub;

  // 1. True Color Dark Matrix: Invert + 180° Hue rotation so water stays deep blue/teal,
  // land stays matte dark space, and foliage stays dark muted green.
  static const List<double> trueColorDarkMatrix = <double>[
     0.517, -1.287, -0.130, 0, 245,
    -0.383, -0.387, -0.130, 0, 245,
    -0.383, -1.287,  0.770, 0, 245,
     0,      0,      0,     1,   0,
  ];

  // 2. Classic RGB Inverted Filter
  static const ColorFilter _classicDarkFilter = ColorFilter.matrix(<double>[
    -0.78, 0.0, 0.0, 0.0, 225.0,
    0.0, -0.78, 0.0, 0.0, 225.0,
    0.0, 0.0, -0.78, 0.0, 225.0,
    0.0, 0.0, 0.0, 1.0, 0.0,
  ]);

  @override
  void initState() {
    super.initState();
    // Hazard flash reflex timer for boat lights
    _hazardTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) {
        setState(() {
          _hazardBlink = !_hazardBlink;
        });
      }
    });

    // Initialize operator device GPS
    DeviceLocationService.instance.init().then((_) {
      if (mounted) setState(() {});
    });

    _deviceLocationSub = DeviceLocationService.instance.positionStream.listen((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _hazardTimer?.cancel();
    _deviceLocationSub?.cancel();
    super.dispose();
  }

  String _getDrawingInstruction(MissionProvider mission) {
    final count = mission.activeDrawingPointsCount;
    final isGrid = mission.interactionMode == MapInteractionMode.drawGridPolygon;
    final targetName = isGrid ? 'Cleaning Zone' : 'Geofence Safe Zone';

    if (count == 0) {
      return 'Click map to place 1st corner dot for $targetName';
    } else if (count == 1) {
      return 'Point 1 placed (dot). Click 2nd point to draw line';
    } else if (count == 2) {
      return 'Line drawn. Click 3rd point to form triangle';
    } else {
      return '$count points placed (polygon). Click more or Finish';
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;
    final boatPos = LatLng(telemetry.lat, telemetry.lng);
    final operatorCoord = DeviceLocationService.instance.currentCoord;

    // Auto-center on boat if follow lock is enabled
    if (mission.followBoat && boat.hasLiveFeed && _isMapReady) {
      if (_lastCenteredBoatPos == null ||
          _lastCenteredBoatPos!.latitude != boatPos.latitude ||
          _lastCenteredBoatPos!.longitude != boatPos.longitude) {
        _lastCenteredBoatPos = boatPos;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_isMapReady) {
            _mapController.move(boatPos, _mapController.camera.zoom);
          }
        });
      }
    }

    // Trigger mission progressions, 100m limits & adaptive route syncs
    WidgetsBinding.instance.addPostFrameCallback((_) {
      mission.checkMissionAndGeofence(telemetry, boat);
    });

    return Stack(
      fit: StackFit.expand,
      children: [
        // Map Canvas with fallback coordinate grid background
        Container(
          color: const Color(0xFF101316),
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: operatorCoord ?? (boat.hasLiveFeed ? boatPos : kDefaultRiverCenter),
              initialZoom: 18.0,
              maxZoom: 20.0,
              minZoom: 4.0,
              onMapReady: () {
                _isMapReady = true;
              },
              onTap: (tapPosition, point) {
                mission.handleMapTap(point, boat);
              },
            ),
            children: [
              // 4-Way Multi-Mode Map Style Tile Layer
              _buildMapTileLayer(mission.mapStyleMode),

              // Sleek Low-Opacity Offline Coordinate Grid Fallback
              _buildOfflineGridFallback(),

              // 100m Max Safety Limit Circle + Operator Accuracy Ring
              _buildSafetyLimitAndOperatorCircles(boat, mission, operatorCoord),

              // Heatmap Layer (Turbidity Blobs)
              if (mission.showHeatmap) _buildHeatmapCircles(mission),

              // Geofence & Lawnmower Polygons (Triangles and N-gons)
              _buildPolygons(mission),

              // Polylines: Reverse Water Route, Lawnmower paths, Flow vectors, Drawn perimeter lines
              _buildPolylines(boat, mission),

              // Drawing Dots / Vertices Layer (Click 1 dot, Click 2 dots, Click 3+ dots)
              _buildDrawingVerticesCircles(mission),

              // Point-of-No-Return (PNR) Safety Range Ring
              if (mission.showPnrRing)
                _buildPnrRing(boatPos, telemetry.estimatedRangeMeters / 2.0),

              // Markers: Operator (Phone/Laptop), Boat with Heading & Lights, Home Dock, Waypoints
              _buildMarkers(boat, mission, boatPos, telemetry.yaw, operatorCoord),
            ],
          ),
        ),

        // Floating Drawing Toolbar (Top-Center)
        if (mission.isDrawing)
          Positioned(
            top: 14,
            left: 20,
            right: 20,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF14171A).withOpacity(0.95),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: mission.interactionMode == MapInteractionMode.drawGridPolygon
                        ? const Color(0xFF7FA688)
                        : const Color(0xFFFF5252),
                    width: 1.5,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Colors.black54, offset: Offset(0, 4), blurRadius: 10),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      mission.interactionMode == MapInteractionMode.drawGridPolygon
                          ? Icons.grid_on
                          : Icons.security,
                      size: 16,
                      color: mission.interactionMode == MapInteractionMode.drawGridPolygon
                          ? const Color(0xFF7FA688)
                          : const Color(0xFFFF5252),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _getDrawingInstruction(mission),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 14),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: Colors.white70,
                      ),
                      onPressed: () => mission.undoLastPoint(),
                      icon: const Icon(Icons.undo, size: 14),
                      label: const Text('Undo', style: TextStyle(fontSize: 11)),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D32),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: mission.activeDrawingPointsCount >= 3
                          ? () => mission.finishDrawing()
                          : null,
                      child: const Text('Finish', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16, color: Color(0xFFFF5252)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => mission.cancelDrawing(),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Floating Two-Color Route Progress Legend (Bottom-Left)
        if (boat.telemetry.mode == 'RTH' ||
            mission.missionStatus == MissionStatus.running ||
            mission.missionStatus == MissionStatus.paused)
          Positioned(
            left: 16,
            bottom: widget.bottomClusterInset,
            child: SafeArea(
              child: LiquidGlassContainer(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                borderRadius: BorderRadius.circular(12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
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
            ),
          ),

        // Floating Map Controls Cluster (Bottom-Right, non-clipped with SafeArea)
        Positioned(
          right: widget.rightClusterInset,
          bottom: widget.bottomClusterInset,
          child: SafeArea(
            child: LiquidGlassContainer(
              padding: const EdgeInsets.all(6),
              borderRadius: BorderRadius.circular(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Zoom In
                  _mapClusterButton(
                    icon: Icons.add,
                    tooltip: 'Zoom In',
                    onPressed: () {
                      _mapController.move(_mapController.camera.center, _mapController.camera.zoom + 1);
                    },
                  ),
                  const SizedBox(height: 6),
                  // Zoom Out
                  _mapClusterButton(
                    icon: Icons.remove,
                    tooltip: 'Zoom Out',
                    onPressed: () {
                      _mapController.move(_mapController.camera.center, _mapController.camera.zoom - 1);
                    },
                  ),
                  const Divider(color: Color(0xFF252B32), height: 14),
                  // Center on Boat / Follow-Lock Toggle
                  _mapClusterButton(
                    icon: Icons.my_location,
                    tooltip: mission.followBoat ? 'Follow Lock: ON' : 'Center on Boat',
                    color: mission.followBoat ? const Color(0xFF7FA688) : Colors.white70,
                    bgColor: mission.followBoat ? const Color(0xFF1E2822) : const Color(0xFF181C20),
                    onPressed: () {
                      mission.toggleFollowBoat();
                      _mapController.move(boatPos, 18.0);
                    },
                  ),
                  const SizedBox(height: 6),
                  // Center on Home Dock
                  _mapClusterButton(
                    icon: Icons.home_work_outlined,
                    tooltip: 'Center on Home Dock',
                    color: const Color(0xFF4DD0E1),
                    onPressed: () {
                      _mapController.move(boat.homeCoord, 18.0);
                    },
                  ),
                  const SizedBox(height: 6),
                  // Center on My Device (Laptop/Phone)
                  _mapClusterButton(
                    icon: Icons.person_pin_circle_outlined,
                    tooltip: 'Center on My Device (You)',
                    color: const Color(0xFF2979FF),
                    onPressed: () {
                      final op = DeviceLocationService.instance.currentCoord;
                      if (op != null) {
                        _mapController.move(op, 18.0);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('GPS not yet available. Waiting for location lock...')),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 6),
                  // Set Home at My Device
                  _mapClusterButton(
                    icon: Icons.add_location_alt_outlined,
                    tooltip: 'Set Home at My Device',
                    color: const Color(0xFF69F0AE),
                    onPressed: () {
                      final op = DeviceLocationService.instance.currentCoord;
                      if (op != null) {
                        boat.setHome(op);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Home Dock set at your device location!')),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Device location not available. Cannot set Home.')),
                        );
                      }
                    },
                  ),
                  const Divider(color: Color(0xFF252B32), height: 14),
                  // Multi-Mode Map Style Switcher
                  _mapClusterButton(
                    icon: _getMapStyleIcon(mission.mapStyleMode),
                    tooltip: _getMapStyleTooltip(mission.mapStyleMode),
                    color: _getMapStyleColor(mission.mapStyleMode),
                    onPressed: () => mission.cycleMapStyleMode(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMapTileLayer(MapStyleMode mode) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.falix.river_boat_controller',
          tileBuilder: (context, tileWidget, tile) {
            return ColorFiltered(
              colorFilter: const ColorFilter.matrix(trueColorDarkMatrix),
              child: tileWidget,
            );
          },
        );

      case MapStyleMode.darkInverted:
        return TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.falix.river_boat_controller',
          tileBuilder: (context, tileWidget, tile) {
            return ColorFiltered(
              colorFilter: _classicDarkFilter,
              child: tileWidget,
            );
          },
        );

      case MapStyleMode.lightDaylight:
        return TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.falix.river_boat_controller',
        );

      case MapStyleMode.satellite:
        return TileLayer(
          urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.falix.river_boat_controller',
        );
    }
  }

  IconData _getMapStyleIcon(MapStyleMode mode) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return Icons.nightlight_round;
      case MapStyleMode.darkInverted:
        return Icons.invert_colors;
      case MapStyleMode.lightDaylight:
        return Icons.wb_sunny_outlined;
      case MapStyleMode.satellite:
        return Icons.satellite_alt_outlined;
    }
  }

  String _getMapStyleTooltip(MapStyleMode mode) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return 'Map: True Dark (Active) — Click to cycle';
      case MapStyleMode.darkInverted:
        return 'Map: Classic Dark (Active) — Click to cycle';
      case MapStyleMode.lightDaylight:
        return 'Map: Daylight Sunlight (Active) — Click to cycle';
      case MapStyleMode.satellite:
        return 'Map: Satellite Imagery (Active) — Click to cycle';
    }
  }

  Color _getMapStyleColor(MapStyleMode mode) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return const Color(0xFF7FA688);
      case MapStyleMode.darkInverted:
        return const Color(0xFFBA68C8);
      case MapStyleMode.lightDaylight:
        return const Color(0xFFFFD740);
      case MapStyleMode.satellite:
        return const Color(0xFF4DD0E1);
    }
  }

  Widget _mapClusterButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color color = Colors.white,
    Color bgColor = const Color(0xFF181C20),
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF252B32)),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }

  Widget _buildOfflineGridFallback() {
    return IgnorePointer(
      child: CustomPaint(
        painter: _OfflineGridPainter(),
        size: Size.infinite,
      ),
    );
  }

  // 100m Safety Limit Radius Circle + Operator GPS Accuracy Ring
  CircleLayer _buildSafetyLimitAndOperatorCircles(BoatProvider boat, MissionProvider mission, LatLng? operatorCoord) {
    final circles = <CircleMarker>[];

    // 1. 100m Safety Boundary Circle around Home Dock
    if (mission.isMaxLimitEnabled) {
      circles.add(
        CircleMarker(
          point: boat.homeCoord,
          radius: mission.maxDistMeters,
          useRadiusInMeter: true,
          color: const Color(0x12FF7043),
          borderColor: const Color(0xFFFF7043),
          borderStrokeWidth: 2.4,
        ),
      );
    } else {
      // Faint grey outline when disabled
      circles.add(
        CircleMarker(
          point: boat.homeCoord,
          radius: mission.maxDistMeters,
          useRadiusInMeter: true,
          color: const Color(0x048E959E),
          borderColor: const Color(0x408E959E),
          borderStrokeWidth: 1.2,
        ),
      );
    }

    // 2. Operator GPS Accuracy Ring
    if (operatorCoord != null) {
      circles.add(
        CircleMarker(
          point: operatorCoord,
          radius: DeviceLocationService.instance.accuracyMeters.clamp(5.0, 35.0),
          useRadiusInMeter: true,
          color: const Color(0x142979FF),
          borderColor: const Color(0x552979FF),
          borderStrokeWidth: 1.4,
        ),
      );
    }

    return CircleLayer(circles: circles);
  }

  CircleLayer _buildHeatmapCircles(MissionProvider mission) {
    final circles = <CircleMarker>[];
    for (var pt in mission.heatmapData) {
      final lat = (pt['lat'] as num).toDouble();
      final lng = (pt['lng'] as num).toDouble();
      final turb = (pt['turbidity'] as num).toDouble();

      Color color;
      if (turb < 25.0) {
        color = const Color(0x554DD0E1);
      } else if (turb < 60.0) {
        color = const Color(0x66FFB74D);
      } else {
        color = const Color(0x77FF5252);
      }

      circles.add(
        CircleMarker(
          point: LatLng(lat, lng),
          radius: 14.0,
          useRadiusInMeter: true,
          color: color,
          borderColor: Colors.transparent,
          borderStrokeWidth: 0,
        ),
      );
    }
    return CircleLayer(circles: circles);
  }

  PolygonLayer _buildPolygons(MissionProvider mission) {
    final polygons = <Polygon>[];

    // Geofence Safe Zone Polygon
    if (mission.geofencePolygon.length >= 3) {
      polygons.add(
        Polygon(
          points: mission.geofencePolygon,
          color: mission.geofenceArmed
              ? const Color(0x22FF5252)
              : const Color(0x10FF5252),
          borderColor: mission.geofenceArmed
              ? const Color(0xFFFF5252)
              : const Color(0xFF8E959E),
          borderStrokeWidth: 2.2,
        ),
      );
    }

    // Lawnmower Grid Zone Polygon
    if (mission.gridPolygon.length >= 3) {
      polygons.add(
        Polygon(
          points: mission.gridPolygon,
          color: const Color(0x227FA688),
          borderColor: const Color(0xFF7FA688),
          borderStrokeWidth: 2.0,
        ),
      );
    }

    return PolygonLayer(polygons: polygons);
  }

  PolylineLayer _buildPolylines(BoatProvider boat, MissionProvider mission) {
    final polylines = <Polyline>[];
    final boatPos = LatLng(boat.telemetry.lat, boat.telemetry.lng);

    // 1. Adaptive Synced Reverse Water Route (Two-color progress split during active RTH)
    if (mission.computedReverseRoute.length >= 2) {
      final isRth = boat.telemetry.mode == 'RTH';
      if (isRth) {
        // Active RTH: Dynamic split into Green (Cleaned/Completed) & Yellow (Remaining Route)
        final split = RiverRouterService.splitRouteAtBoat(mission.computedReverseRoute, boatPos);
        if (split.completedCleanedPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.completedCleanedPoints,
              strokeWidth: 4.5,
              color: const Color(0xFF22C55E), // Vibrant Green = Cleaned / Traveled
            ),
          );
        }
        if (split.remainingPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.remainingPoints,
              strokeWidth: 4.5,
              color: const Color(0xFFFACC15), // High-contrast Yellow = Remaining Ahead
            ),
          );
        }
      } else {
        // Inactive preview: Subtle cyan route
        polylines.add(
          Polyline(
            points: mission.computedReverseRoute,
            strokeWidth: 2.2,
            color: const Color(0x994DD0E1),
          ),
        );
      }
    }

    // 2. Grid Polygon Connecting Line or Boundary
    if (mission.gridPolygon.length == 2) {
      polylines.add(
        Polyline(
          points: mission.gridPolygon,
          strokeWidth: 3.0,
          color: const Color(0xFF7FA688),
        ),
      );
    } else if (mission.gridPolygon.length >= 3) {
      polylines.add(
        Polyline(
          points: [...mission.gridPolygon, mission.gridPolygon.first],
          strokeWidth: 2.2,
          color: const Color(0xFF7FA688),
        ),
      );
    }

    // 3. Geofence Safe Zone Connecting Line or Boundary
    if (mission.geofencePolygon.length == 2) {
      polylines.add(
        Polyline(
          points: mission.geofencePolygon,
          strokeWidth: 3.0,
          color: const Color(0xFFFF5252),
        ),
      );
    } else if (mission.geofencePolygon.length >= 3) {
      polylines.add(
        Polyline(
          points: [...mission.geofencePolygon, mission.geofencePolygon.first],
          strokeWidth: 2.5,
          color: const Color(0xFFFF5252),
        ),
      );
    }

    // 4. Lawnmower Zig-zag Path (Two-color progress split during active Sweep)
    if (mission.lawnmowerWaypoints.length >= 2) {
      final sweepPts = mission.lawnmowerWaypoints.map((w) => w.point).toList();
      final bool isSweepActive = mission.missionStatus == MissionStatus.running ||
          mission.missionStatus == MissionStatus.paused;

      if (isSweepActive) {
        // Active Sweep: Dynamic split into Green (Cleaned) and Yellow (Remaining)
        final split = RiverRouterService.splitRouteAtBoat(
          sweepPts,
          boatPos,
          activeWaypointIndex: mission.currentWaypointIndex,
        );
        if (split.completedCleanedPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.completedCleanedPoints,
              strokeWidth: 4.5,
              color: const Color(0xFF22C55E), // Vibrant Green = Cleaned Path
            ),
          );
        }
        if (split.remainingPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.remainingPoints,
              strokeWidth: 4.5,
              color: const Color(0xFFFACC15), // High-contrast Yellow = Remaining Route
            ),
          );
        }
      } else {
        // Preview: Full cyan path
        polylines.add(
          Polyline(
            points: sweepPts,
            strokeWidth: 2.8,
            color: const Color(0xFF4DD0E1),
          ),
        );
      }
    }

    // 5. River Flow Vectors
    if (mission.showFlowVectors) {
      for (var vec in mission.flowVectors) {
        polylines.add(
          Polyline(
            points: [vec.startPoint, vec.endPoint],
            strokeWidth: 3.2,
            color: const Color(0xFFFFAB40),
          ),
        );
      }
    }

    return PolylineLayer(polylines: polylines);
  }

  CircleLayer _buildDrawingVerticesCircles(MissionProvider mission) {
    final circles = <CircleMarker>[];

    // Grid cleaning zone dots
    for (int i = 0; i < mission.gridPolygon.length; i++) {
      circles.add(
        CircleMarker(
          point: mission.gridPolygon[i],
          radius: 7.0,
          color: const Color(0xFF7FA688),
          borderColor: Colors.white,
          borderStrokeWidth: 2.5,
        ),
      );
    }

    // Geofence safe zone dots
    for (int i = 0; i < mission.geofencePolygon.length; i++) {
      circles.add(
        CircleMarker(
          point: mission.geofencePolygon[i],
          radius: 7.0,
          color: const Color(0xFFFF5252),
          borderColor: Colors.white,
          borderStrokeWidth: 2.5,
        ),
      );
    }

    return CircleLayer(circles: circles);
  }

  CircleLayer _buildPnrRing(LatLng boatPos, double radiusMeters) {
    return CircleLayer(
      circles: [
        CircleMarker(
          point: boatPos,
          radius: radiusMeters > 5 ? radiusMeters : 5,
          useRadiusInMeter: true,
          color: const Color(0x14FF7043),
          borderColor: const Color(0x99FF7043),
          borderStrokeWidth: 1.5,
        ),
      ],
    );
  }

  MarkerLayer _buildMarkers(
    BoatProvider boat,
    MissionProvider mission,
    LatLng boatPos,
    double yaw,
    LatLng? operatorCoord,
  ) {
    final markers = <Marker>[];

    // 1. Home Base Marker (Cyan/Green Pin with Flag Icon)
    markers.add(
      Marker(
        point: boat.homeCoord,
        width: 40,
        height: 40,
        child: const Tooltip(
          message: 'Saved Home Dock',
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(Icons.location_on, color: Color(0xFF2F8FA3), size: 40),
              Positioned(
                top: 8,
                child: Icon(Icons.home, color: Colors.white, size: 16),
              ),
            ],
          ),
        ),
      ),
    );

    // 2. 100m Safety Limit Boundary Edge Label Marker (Placed on Northern perimeter of circle)
    final limitEdgeCoord = LatLng(
      boat.homeCoord.latitude + (mission.maxDistMeters / 111139.0),
      boat.homeCoord.longitude,
    );
    markers.add(
      Marker(
        point: limitEdgeCoord,
        width: 90,
        height: 26,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: mission.isMaxLimitEnabled ? const Color(0xFF332014) : const Color(0xFF1E2228),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: mission.isMaxLimitEnabled ? const Color(0xFFFF7043) : const Color(0xFF8E959E),
              width: 1.2,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            mission.isMaxLimitEnabled ? '100m LIMIT' : 'LIMIT OFF',
            style: TextStyle(
              color: mission.isMaxLimitEnabled ? const Color(0xFFFFAB91) : const Color(0xFF8E959E),
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );

    // 3. Operator Device Location Marker (Pulsing blue dot showing where person holding laptop/phone is standing)
    if (operatorCoord != null) {
      markers.add(
        Marker(
          point: operatorCoord,
          width: 32,
          height: 32,
          child: const Tooltip(
            message: 'Operator Location (Your Phone/Laptop)',
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0x332979FF),
                    ),
                  ),
                ),
                SizedBox(
                  width: 14,
                  height: 14,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF2979FF),
                      border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2.2)),
                      boxShadow: [
                        BoxShadow(color: Color(0x992979FF), blurRadius: 6, spreadRadius: 2),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 4. Tap-to-Navigate Target Marker
    if (mission.tapWaypoint != null) {
      markers.add(
        Marker(
          point: mission.tapWaypoint!,
          width: 36,
          height: 36,
          child: const Tooltip(
            message: 'Active Target Waypoint',
            child: Icon(Icons.location_on, color: Color(0xFFFFB74D), size: 36),
          ),
        ),
      );
    }

    // 5. Lawnmower Mission Waypoint Markers
    for (var wp in mission.lawnmowerWaypoints) {
      final isCurrent = mission.missionStatus == MissionStatus.running &&
          mission.currentWaypointIndex == (wp.index - 1);

      markers.add(
        Marker(
          point: wp.point,
          width: 22,
          height: 22,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: wp.reached
                  ? const Color(0xFF2E7D32)
                  : (isCurrent ? const Color(0xFFFFB74D) : const Color(0xFF181C20)),
              border: Border.all(
                color: isCurrent ? Colors.white : const Color(0xFF7FA688),
                width: isCurrent ? 2 : 1,
              ),
            ),
            child: Center(
              child: Text(
                '${wp.index}',
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
          ),
        ),
      );
    }

    // 6. Catamaran Boat Marker with Forward Headlights, Rear Brake Lights, & Honest Translucent State
    final hasLive = boat.hasLiveFeed;
    final isDisconnected = !boat.isConnected;
    final hazardActive = isDisconnected && _hazardBlink;
    final headlightsOn = hasLive ? (boat.telemetry.headlights || hazardActive) : false;
    final brakeLightsOn = hasLive
        ? (boat.telemetry.brakelights ||
            boat.telemetry.mode == 'STOP' ||
            boat.leftMotorPwm < 0 ||
            boat.rightMotorPwm < 0 ||
            hazardActive)
        : false;

    final boatWidget = Transform.rotate(
      angle: yaw * pi / 180.0,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Canvas: Forward Headlight Beam Cone & Rear Brake Light Wash
          Positioned.fill(
            child: CustomPaint(
              painter: _BoatLightsPainter(
                hasHeadlights: headlightsOn,
                hasBrakelights: brakeLightsOn,
              ),
            ),
          ),

          // Catamaran Twin Pontoons Representation
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2822),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF7FA688), width: 1.8),
                ),
              ),
              const SizedBox(width: 16),
              Container(
                width: 8,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2822),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF7FA688), width: 1.8),
                ),
              ),
            ],
          ),

          // Front Headlight LED Emitters (Tips of twin pontoons)
          if (headlightsOn) ...[
            Positioned(
              top: 24,
              left: 30,
              child: Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFFFFF59D),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 24,
              right: 30,
              child: Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFFFFF59D),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Rear Brake Light LED Emitters (Sterns of twin pontoons)
          if (brakeLightsOn) ...[
            Positioned(
              bottom: 24,
              left: 29,
              child: Container(
                width: 8,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: const Color(0xFFFF1744),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0xFFFF1744),
                      blurRadius: 10,
                      spreadRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 24,
              right: 29,
              child: Container(
                width: 8,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: const Color(0xFFFF1744),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0xFFFF1744),
                      blurRadius: 10,
                      spreadRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Positioned(
              bottom: 25,
              left: 30,
              child: Container(
                width: 6,
                height: 3,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(1),
                  color: const Color(0xFF4A1515),
                ),
              ),
            ),
            Positioned(
              bottom: 25,
              right: 30,
              child: Container(
                width: 6,
                height: 3,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(1),
                  color: const Color(0xFF4A1515),
                ),
              ),
            ),
          ],

          // Front Conveyor Belt (0.85m Span)
          Positioned(
            top: 36,
            child: Container(
              width: 36,
              height: 7,
              decoration: BoxDecoration(
                color: boat.telemetry.conveyor == 1
                    ? const Color(0xFF69F0AE)
                    : (boat.telemetry.conveyor == -1
                        ? const Color(0xFFFF5252)
                        : const Color(0xFF7FA688)),
                borderRadius: BorderRadius.circular(2),
                boxShadow: [
                  if (boat.telemetry.conveyor != 0)
                    BoxShadow(
                      color: (boat.telemetry.conveyor == 1 ? const Color(0xFF69F0AE) : const Color(0xFFFF5252)).withOpacity(0.5),
                      blurRadius: 4,
                    ),
                ],
              ),
            ),
          ),

          // Directional Bow Pointer
          const Positioned(
            top: 34,
            child: Icon(Icons.arrow_drop_up, color: Colors.white, size: 18),
          ),
        ],
      ),
    );

    markers.add(
      Marker(
        point: boatPos,
        width: 90,
        height: 90,
        child: hasLive
            ? boatWidget
            : Opacity(
                opacity: 0.45,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    boatWidget,
                    Positioned(
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF181C20),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF8E959E), width: 0.8),
                        ),
                        child: const Text(
                          'LAST KNOWN',
                          style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.bold, color: Colors.white70),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );

    return MarkerLayer(markers: markers);
  }
}

class _BoatLightsPainter extends CustomPainter {
  final bool hasHeadlights;
  final bool hasBrakelights;

  _BoatLightsPainter({
    required this.hasHeadlights,
    required this.hasBrakelights,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2.0;
    final centerY = size.height / 2.0;

    // 1. Forward Headlights Beam
    if (hasHeadlights) {
      final conePaint = Paint()
        ..shader = RadialGradient(
          center: Alignment.bottomCenter,
          radius: 1.0,
          colors: const [
            Color(0xD0FFF9C4),
            Color(0x70FFF59D),
            Color(0x20FFF9C4),
            Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.35, 0.75, 1.0],
        ).createShader(Rect.fromLTWH(centerX - 42, 0, 84, centerY - 6))
        ..style = PaintingStyle.fill;

      final conePath = Path()
        ..moveTo(centerX, centerY - 12)
        ..lineTo(centerX - 42, 0)
        ..lineTo(centerX + 42, 0)
        ..close();

      canvas.drawPath(conePath, conePaint);

      final rayPaint = Paint()
        ..color = const Color(0xB0FFFDE7)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      canvas.drawLine(Offset(centerX - 12, centerY - 18), Offset(centerX - 24, 0), rayPaint);
      canvas.drawLine(Offset(centerX + 12, centerY - 18), Offset(centerX + 24, 0), rayPaint);
    } else {
      final navPaint = Paint()
        ..color = const Color(0x187FA688)
        ..style = PaintingStyle.fill;

      final navPath = Path()
        ..moveTo(centerX, centerY)
        ..lineTo(centerX - 20, centerY - 28)
        ..lineTo(centerX + 20, centerY - 28)
        ..close();

      canvas.drawPath(navPath, navPaint);
    }

    // 2. Rear Brake Light Wash
    if (hasBrakelights) {
      final brakeWashPaint = Paint()
        ..shader = RadialGradient(
          center: Alignment.topCenter,
          radius: 0.95,
          colors: const [
            Color(0x95FF1744),
            Color(0x40D50000),
            Color(0x00FF1744),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromLTWH(centerX - 35, centerY + 18, 70, size.height - (centerY + 18)))
        ..style = PaintingStyle.fill;

      final brakeWashPath = Path()
        ..moveTo(centerX - 16, centerY + 18)
        ..lineTo(centerX - 34, size.height)
        ..lineTo(centerX + 34, size.height)
        ..lineTo(centerX + 16, centerY + 18)
        ..close();

      canvas.drawPath(brakeWashPath, brakeWashPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BoatLightsPainter oldDelegate) =>
      oldDelegate.hasHeadlights != hasHeadlights ||
      oldDelegate.hasBrakelights != hasBrakelights;
}

class _OfflineGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF252B32).withOpacity(0.12)
      ..strokeWidth = 1.0;

    const spacing = 45.0;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
