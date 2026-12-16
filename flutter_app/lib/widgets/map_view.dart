import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/compass_heading_service.dart';
import '../services/device_location_service.dart';
import '../services/river_router_service.dart';
import '../theme/rivsweep_theme.dart';
import 'catamaran_marker.dart';
import 'liquid_glass.dart';

class RiverMapView extends StatefulWidget {
  final double leftClusterInset;
  final double rightClusterInset;
  final double bottomClusterInset;

  const RiverMapView({
    super.key,
    this.leftClusterInset = 12.0,
    this.rightClusterInset = 16.0,
    this.bottomClusterInset = 16.0,
  });

  @override
  State<RiverMapView> createState() => _RiverMapViewState();
}

class _RiverMapViewState extends State<RiverMapView>
    with SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  LatLng? _lastCenteredBoatPos;
  Timer? _hazardTimer;
  bool _hazardBlink = false;
  bool _isMapReady = false;
  double _currentMapBearingDeg = 0.0;
  AnimationController? _rotationResetController;
  Animation<double>? _rotationResetAnim;
  StreamSubscription? _deviceLocationSub;
  StreamSubscription? _mapEventSub;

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

    _mapEventSub = _mapController.mapEventStream.listen((_) {
      GlassBackdropRegistry.instance.requestCapture(settleTiles: true);
    });
  }

  @override
  void dispose() {
    _rotationResetController?.dispose();
    _hazardTimer?.cancel();
    _deviceLocationSub?.cancel();
    _mapEventSub?.cancel();
    super.dispose();
  }

  void _resetMapNorthUp() {
    if (!_isMapReady) return;
    final startAngle = _currentMapBearingDeg;
    final delta = CompassHeadingMath.shortestDeltaDeg(startAngle, 0.0);
    if (delta.abs() < 0.2) {
      _mapController.rotate(0.0);
      setState(() => _currentMapBearingDeg = 0.0);
      return;
    }

    _rotationResetController?.dispose();
    _rotationResetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _rotationResetAnim = Tween<double>(
      begin: startAngle,
      end: startAngle + delta,
    ).animate(
      CurvedAnimation(
        parent: _rotationResetController!,
        curve: Curves.easeOutCubic,
      ),
    )..addListener(() {
        if (!_isMapReady) return;
        final nextRot = CompassHeadingMath.wrap360(_rotationResetAnim!.value);
        _mapController.rotate(nextRot);
        setState(() => _currentMapBearingDeg = nextRot);
      });

    _rotationResetController!.forward();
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
    final boatPos = boat.effectiveBoatMapPos;
    final operatorCoord = DeviceLocationService.instance.currentCoord;

    final headingSol = boat.evaluateHeadingForBearing(_currentMapBearingDeg);

    // Auto-center on boat if follow lock is enabled and boat has a real GPS fix,
    // and optionally lock map bearing to boat heading when heading is available (Part D2).
    if (_isMapReady && boat.hasLiveFeed) {
      final posChanged = telemetry.hasValidGpsCoord &&
          (_lastCenteredBoatPos == null ||
              _lastCenteredBoatPos!.latitude != boatPos.latitude ||
              _lastCenteredBoatPos!.longitude != boatPos.longitude);
      if (mission.followBoat && posChanged) {
        _lastCenteredBoatPos = boatPos;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_isMapReady) {
            _mapController.move(boatPos, _mapController.camera.zoom);
          }
        });
      }
      if (mission.lockMapToHeading && headingSol.isAvailable) {
        final desiredRotation = CompassHeadingMath.wrap360(-headingSol.trueHeadingDeg);
        if (CompassHeadingMath.shortestDeltaDeg(_currentMapBearingDeg, desiredRotation).abs() > 1.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_isMapReady) {
              _mapController.rotate(desiredRotation);
            }
          });
        }
      }
    }

    final p = RivSweepTheme.of(context);

    // Trigger mission progressions, 100m limits & adaptive route syncs
    WidgetsBinding.instance.addPostFrameCallback((_) {
      mission.checkMissionAndGeofence(telemetry, boat);
    });

    return GlassBackdropHost(
      background: Container(
        color: p.offlineMapBg,
        child: FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            backgroundColor: p.offlineMapBg,
            initialCenter: operatorCoord ?? boatPos,
            initialZoom: 18.0,
            maxZoom: 20.0,
            minZoom: 4.0,
            onMapReady: () {
              _isMapReady = true;
              GlassBackdropRegistry.instance.requestCapture(settleTiles: true);
            },
            onPositionChanged: (camera, _) {
              GlassBackdropRegistry.instance.requestCapture(settleTiles: true);
              final rot = CompassHeadingMath.wrap360(camera.rotation);
              if ((rot - _currentMapBearingDeg).abs() > 0.2 && mounted) {
                setState(() => _currentMapBearingDeg = rot);
              }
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
      overlay: Stack(
        fit: StackFit.expand,
        children: [

        // Floating Liquid Glass Drawing Toolbar (Top-Center)
        if (mission.isDrawing)
          Positioned(
            top: 80,
            left: 16,
            right: widget.rightClusterInset + 8,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(24),
                  accentColor: mission.interactionMode == MapInteractionMode.drawGridPolygon
                      ? LiquidGlassTheme.accentRiverOlive
                      : LiquidGlassTheme.accentCoralDanger,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mission.interactionMode == MapInteractionMode.drawGridPolygon
                            ? Icons.grid_on
                            : Icons.security,
                        size: 16,
                        color: mission.interactionMode == MapInteractionMode.drawGridPolygon
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.accentCoralDanger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _getDrawingInstruction(mission),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            shadows: LiquidGlassTheme.glassTextShadow,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      LiquidGlassButton(
                        borderRadius: BorderRadius.circular(12),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        onTap: () => mission.undoLastPoint(),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.undo, size: 13, color: Colors.white70),
                            SizedBox(width: 4),
                            Text('Undo', style: TextStyle(fontSize: 11, color: Colors.white)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      LiquidGlassButton(
                        borderRadius: BorderRadius.circular(12),
                        backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.28),
                        borderColor: LiquidGlassTheme.accentRiverOlive,
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        isDisabled: mission.activeDrawingPointsCount < 3,
                        onTap: mission.activeDrawingPointsCount >= 3
                            ? () => mission.finishDrawing()
                            : null,
                        child: const Text(
                          'Finish',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 6),
                      LiquidGlassOrb(
                        size: 28,
                        accentColor: LiquidGlassTheme.accentCoralDanger,
                        onTap: () => mission.cancelDrawing(),
                        tooltip: 'Cancel Drawing',
                        child: const Icon(Icons.close, size: 14, color: LiquidGlassTheme.accentCoralDanger),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Map Tile Attribution Chip (H10: required by OSM / Esri, readable on light & dark)
        Positioned(
          left: widget.leftClusterInset,
          bottom: widget.bottomClusterInset,
          child: SafeArea(
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: RivSweepTheme.space8,
                  vertical: RivSweepTheme.space4,
                ),
                decoration: BoxDecoration(
                  color: p.panelSurface,
                  borderRadius: RivSweepTheme.borderControl,
                  border: Border.all(color: p.rimLightEdge, width: 1.0),
                ),
                child: Text(
                  mission.mapStyleMode == MapStyleMode.satellite
                      ? 'Imagery © Esri, Maxar, Earthstar Geographics'
                      : 'Map data © OpenStreetMap contributors',
                  style: p.headerLabel.copyWith(color: p.textSecondary),
                ),
              ),
            ),
          ),
        ),

        // Floating Two-Color Route Progress Legend (S6, stacked cleanly above attribution)
        if (boat.telemetry.mode == 'RTH' ||
            mission.missionStatus == MissionStatus.running ||
            mission.missionStatus == MissionStatus.paused)
          Positioned(
            left: widget.leftClusterInset,
            bottom: widget.bottomClusterInset + 32,
            child: SafeArea(
              child: LiquidGlassLens(
                variant: LiquidGlassVariant.frostedSheet,
                padding: const EdgeInsets.symmetric(
                  horizontal: RivSweepTheme.space12,
                  vertical: RivSweepTheme.space8,
                ),
                borderRadius: RivSweepTheme.borderCard,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.mapCleanedTrack,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: RivSweepTheme.space4),
                    Text(
                      'Cleaned',
                      style: p.pill.copyWith(color: p.mapCleanedTrack),
                    ),
                    const SizedBox(width: RivSweepTheme.space12),
                    Container(
                      width: 12,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.mapRemainingTrack,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: RivSweepTheme.space4),
                    Text(
                      'Remaining',
                      style: p.pill.copyWith(color: p.mapRemainingTrack),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Floating 8-Button Grouped 48dp Map Control Stack (H8 & S4)
        Positioned(
          right: widget.rightClusterInset,
          bottom: widget.bottomClusterInset,
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Group 1 (Top): Compass, Recentre on boat
                if (mission.alwaysShowCompass ||
                    mission.lockMapToHeading ||
                    CompassHeadingMath.shortestDeltaDeg(_currentMapBearingDeg, 0.0).abs() > 0.8) ...[
                  GestureDetector(
                    onLongPress: () {
                      mission.toggleLockMapToHeading();
                      LiquidGlassToast.show(
                        context,
                        mission.lockMapToHeading
                            ? 'Compass locked to boat heading'
                            : 'Compass unlocked',
                        icon: Icons.explore_rounded,
                        accentColor: mission.lockMapToHeading ? p.safeGreen : p.infoBlue,
                      );
                    },
                    child: LiquidGlassOrb(
                      size: RivSweepTheme.minTouchTarget,
                      isSelected: mission.lockMapToHeading,
                      accentColor: mission.lockMapToHeading ? p.safeGreen : p.infoBlue,
                      semanticLabel: 'Map compass',
                      tooltip: mission.lockMapToHeading
                          ? 'Compass locked to boat (tap for north-up, long-press to unlock)'
                          : 'Compass (tap for north-up, long-press to lock)',
                      onTap: () {
                        if (mission.lockMapToHeading) {
                          mission.toggleLockMapToHeading(false);
                        }
                        _resetMapNorthUp();
                      },
                      child: Transform.rotate(
                        angle: _currentMapBearingDeg * pi / 180.0,
                        child: CustomPaint(
                          size: const Size(24, 24),
                          painter: _CompassNeedlePainter(locked: mission.lockMapToHeading),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: RivSweepTheme.space8),
                ],
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Recentre on boat',
                  tooltip: mission.followBoat
                      ? 'Recentre on boat (Follow on)'
                      : 'Recentre on boat',
                  isSelected: mission.followBoat,
                  accentColor: p.safeGreen,
                  onTap: () {
                    mission.toggleFollowBoat();
                    _mapController.move(boatPos, 18.0);
                  },
                  child: Icon(
                    Icons.my_location_rounded,
                    color: mission.followBoat ? p.safeGreen : p.textPrimary,
                    size: 20,
                  ),
                ),

                const SizedBox(height: RivSweepTheme.space12),

                // Group 2 (Middle): Zoom in, Zoom out
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Zoom in',
                  tooltip: 'Zoom in',
                  onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom + 1),
                  child: Icon(Icons.add_rounded, color: p.textPrimary, size: 22),
                ),
                const SizedBox(height: RivSweepTheme.space8),
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Zoom out',
                  tooltip: 'Zoom out',
                  onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom - 1),
                  child: Icon(Icons.remove_rounded, color: p.textPrimary, size: 22),
                ),

                const SizedBox(height: RivSweepTheme.space12),

                // Group 3 (Bottom): Layers, Set home, Waypoint / Operator, Map settings (H8, S4)
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Map layers',
                  tooltip: _getMapStyleTooltip(mission.mapStyleMode),
                  isSelected: mission.mapStyleMode == MapStyleMode.satellite,
                  accentColor: _getMapStyleColor(mission.mapStyleMode, p),
                  onTap: () {
                    mission.cycleMapStyleMode();
                    LiquidGlassToast.show(
                      context,
                      _getMapStyleTooltip(mission.mapStyleMode),
                      icon: _getMapStyleIcon(mission.mapStyleMode),
                      accentColor: _getMapStyleColor(mission.mapStyleMode, p),
                    );
                  },
                  child: Icon(
                    _getMapStyleIcon(mission.mapStyleMode),
                    color: _getMapStyleColor(mission.mapStyleMode, p),
                    size: 20,
                  ),
                ),
                const SizedBox(height: RivSweepTheme.space8),
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Set home',
                  tooltip: 'Center home dock',
                  accentColor: p.infoBlue,
                  onTap: () => _mapController.move(boat.homeCoord, 18.0),
                  child: Icon(Icons.home_work_outlined, color: p.infoBlue, size: 20),
                ),
                const SizedBox(height: RivSweepTheme.space8),
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Operator location or waypoint',
                  tooltip: 'Center on operator GPS',
                  accentColor: p.infoBlue,
                  onTap: () {
                    final op = DeviceLocationService.instance.currentCoord;
                    if (op != null) {
                      _mapController.move(op, 18.0);
                    } else {
                      LiquidGlassToast.show(
                        context,
                        'Waiting for device GPS lock',
                        icon: Icons.gps_not_fixed_rounded,
                        accentColor: p.warnAmber,
                      );
                    }
                  },
                  child: Icon(Icons.person_pin_circle_outlined, color: p.infoBlue, size: 20),
                ),
                const SizedBox(height: RivSweepTheme.space8),
                LiquidGlassOrb(
                  size: RivSweepTheme.minTouchTarget,
                  semanticLabel: 'Map settings',
                  tooltip: 'Map and display settings',
                  accentColor: p.infoBlue,
                  onTap: () => _openMapSettingsDialog(context, mission),
                  child: Icon(Icons.tune_rounded, color: p.textPrimary, size: 20),
                ),
              ],
            ),
          ),
        ),
        ],
      ),
    );
  }

  void _openMapSettingsDialog(BuildContext context, MissionProvider mission) {
    showLiquidGlassDialog<void>(
      context: context,
      maxWidth: 380,
      builder: (ctx) => Consumer<MissionProvider>(
        builder: (context, m, _) {
          final p = RivSweepTheme.of(context);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 20, color: p.infoBlue),
                  const SizedBox(width: RivSweepTheme.space8),
                  Expanded(
                    child: Text('Map settings', style: p.titleScreen),
                  ),
                  LiquidGlassOrb(
                    size: 36,
                    tooltip: 'Close',
                    onTap: () => Navigator.of(ctx).pop(),
                    child: Icon(Icons.close, size: 18, color: p.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: RivSweepTheme.space12),
              LiquidGlassSwitchRow(
                title: 'Always show map compass',
                subtitle: 'Keep the north compass visible even when oriented north-up',
                value: m.alwaysShowCompass,
                activeColor: p.infoBlue,
                leadingIcon: Icons.explore_outlined,
                onChanged: (v) => m.toggleAlwaysShowCompass(v),
              ),
              const SizedBox(height: RivSweepTheme.space8),
              LiquidGlassSwitchRow(
                title: 'Outdoor high-brightness mode',
                subtitle: 'Switch panels and cards to high-contrast daylight theme',
                value: m.highBrightnessMode,
                activeColor: p.safeGreen,
                leadingIcon: Icons.wb_sunny_outlined,
                onChanged: (v) => m.setHighBrightnessMode(v),
              ),
              const SizedBox(height: RivSweepTheme.space12),
              Text('TILE STYLE', style: p.sectionLabel),
              const SizedBox(height: RivSweepTheme.space8),
              LiquidGlassSegmentedControl(
                selectedIndex: m.mapStyleMode.index,
                items: const ['Dark', 'Muted', 'Daylight', 'Satellite'],
                activeColor: p.infoBlue,
                onSelect: (idx) => m.setMapStyleMode(MapStyleMode.values[idx]),
              ),
            ],
          );
        },
      ),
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
        return Icons.layers_rounded;
      case MapStyleMode.darkInverted:
        return Icons.dark_mode_rounded;
      case MapStyleMode.lightDaylight:
        return Icons.wb_sunny_rounded;
      case MapStyleMode.satellite:
        return Icons.satellite_alt_rounded;
    }
  }

  String _getMapStyleTooltip(MapStyleMode mode) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return 'Map layer: Dark';
      case MapStyleMode.darkInverted:
        return 'Map layer: Muted';
      case MapStyleMode.lightDaylight:
        return 'Map layer: Daylight';
      case MapStyleMode.satellite:
        return 'Map layer: Satellite';
    }
  }

  Color _getMapStyleColor(MapStyleMode mode, RivSweepPalette p) {
    switch (mode) {
      case MapStyleMode.darkTrueColor:
        return p.textPrimary;
      case MapStyleMode.darkInverted:
        return p.textSecondary;
      case MapStyleMode.lightDaylight:
        return p.warnAmber;
      case MapStyleMode.satellite:
        return p.infoBlue;
    }
  }

  Widget _buildOfflineGridFallback() {
    final p = RivSweepTheme.of(context);
    return IgnorePointer(
      child: CustomPaint(
        painter: _OfflineGridPainter(gridColor: p.offlineMapGrid),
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

    // Offline-safe built-in river channel silhouette so map never appears blank offline
    if (mission.geofencePolygon.length < 3) {
      polygons.add(
        Polygon(
          points: RiverRouterService.kDefaultGomtiRiverPolygon,
          color: const Color(0x1638BDF8),
          borderColor: const Color(0x4538BDF8),
          borderStrokeWidth: 1.5,
        ),
      );
    }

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
      final isRth = boat.isConnected && boat.hasLiveFeed && boat.telemetry.mode == 'RTH';
      if (isRth) {
        // Active RTH: Dynamic split into Green (Cleaned/Completed) & Amber (Remaining Route)
        final split = RiverRouterService.splitRouteAtBoat(mission.computedReverseRoute, boatPos);
    final p = RivSweepTheme.of(context);
    if (split.completedCleanedPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.completedCleanedPoints,
              strokeWidth: 4.5,
              color: p.mapCleanedTrack,
            ),
          );
        }
        if (split.remainingPoints.length >= 2) {
          polylines.add(
            Polyline(
              points: split.remainingPoints,
              strokeWidth: 4.5,
              color: p.mapRemainingTrack,
            ),
          );
        }
      } else {
        // Inactive preview: Sky Cyan route with outer glow
        polylines.add(
          Polyline(
            points: mission.computedReverseRoute,
            strokeWidth: 7.0,
            color: LiquidGlassTheme.accentCyanNav.withOpacity(0.22),
          ),
        );
        polylines.add(
          Polyline(
            points: mission.computedReverseRoute,
            strokeWidth: 4.5,
            color: LiquidGlassTheme.accentCyanNav,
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
      final bool isSweepActive = (mission.missionStatus == MissionStatus.running ||
              mission.missionStatus == MissionStatus.paused) &&
          boat.isConnected &&
          boat.hasLiveFeed &&
          mission.currentWaypointIndex > 0;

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
        // When boat is not connected or mission hasn't started, entire route is remaining (Yellow/Planned),
        // NEVER show green completed path when boat hasn't cleaned anything!
        polylines.add(
          Polyline(
            points: sweepPts,
            strokeWidth: 4.5,
            color: const Color(0xFFFACC15), // High-contrast Yellow = Remaining Route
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

    // 1. Home Base Marker (Rendered UNDER boat layer: 34x34 glass ring with "H" icon)
    markers.add(
      Marker(
        point: boat.homeCoord,
        width: 34,
        height: 34,
        child: HomeDockPadMarker(
          size: 34,
          isArmed: mission.geofenceArmed,
        ),
      ),
    );

    // 2. 100m Safety Limit Boundary Edge Label Marker (H9: mapLabel dark halo)
    final p = RivSweepTheme.of(context);
    final limitEdgeCoord = LatLng(
      boat.homeCoord.latitude + (mission.maxDistMeters / 111139.0),
      boat.homeCoord.longitude,
    );
    markers.add(
      Marker(
        point: limitEdgeCoord,
        width: 116,
        height: 28,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: RivSweepTheme.space8, vertical: RivSweepTheme.space4),
          decoration: BoxDecoration(
            color: p.panelSurface,
            borderRadius: RivSweepTheme.borderControl,
            border: Border.all(
              color: mission.isMaxLimitEnabled ? p.safeGreen : p.neutralGrey,
              width: 1.0,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            mission.isMaxLimitEnabled ? 'Geofence 100 m' : 'Geofence off',
            style: p.mapLabel,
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
                  ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.85)
                  : (isCurrent
                      ? LiquidGlassTheme.accentAmberWarn.withOpacity(0.85)
                      : const Color(0x990C121A)),
              border: Border.all(
                color: isCurrent ? Colors.white : LiquidGlassTheme.accentRiverOlive,
                width: isCurrent ? 2 : 1,
              ),
            ),
            child: Center(
              child: Text(
                '${wp.index}',
                style: p.mapLabel,
              ),
            ),
          ),
        ),
      );
    }

    // 6. Catamaran Boat Marker (Top-down hydrodynamic vector craft + Heading Stick + Last-Seen)
    markers.add(
      Marker(
        point: boatPos,
        width: 172,
        height: 184,
        child: CatamaranMapMarker(
          yaw: yaw,
          mode: boat.telemetry.mode,
          conveyorState: boat.telemetry.conveyor,
          headlights: boat.telemetry.headlights,
          leftPwm: boat.leftMotorPwm,
          rightPwm: boat.rightMotorPwm,
          speed: boat.telemetry.speed,
          hasLiveFeed: boat.hasLiveFeed,
          size: 56.0,
          headingSolution: boat.evaluateHeadingForBearing(_currentMapBearingDeg),
          lastSeenAgeText: boat.lastSeenAgeText,
        ),
      ),
    );

    return MarkerLayer(markers: markers);
  }
}

class _OfflineGridPainter extends CustomPainter {
  final Color gridColor;

  _OfflineGridPainter({required this.gridColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    const spacing = 48.0;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OfflineGridPainter oldDelegate) =>
      oldDelegate.gridColor != gridColor;
}

class _CompassNeedlePainter extends CustomPainter {
  final bool locked;

  _CompassNeedlePainter({required this.locked});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final northTip = Offset(c.dx, c.dy - size.height * 0.42);
    final southTip = Offset(c.dx, c.dy + size.height * 0.42);
    final leftWing = Offset(c.dx - 4.2, c.dy);
    final rightWing = Offset(c.dx + 4.2, c.dy);

    final northPath = Path()
      ..moveTo(northTip.dx, northTip.dy)
      ..lineTo(rightWing.dx, rightWing.dy)
      ..lineTo(leftWing.dx, leftWing.dy)
      ..close();

    final southPath = Path()
      ..moveTo(southTip.dx, southTip.dy)
      ..lineTo(rightWing.dx, rightWing.dy)
      ..lineTo(leftWing.dx, leftWing.dy)
      ..close();

    canvas.drawPath(
      northPath,
      Paint()..color = locked ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger,
    );
    canvas.drawPath(
      southPath,
      Paint()..color = Colors.white70,
    );
    canvas.drawCircle(c, 2.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_CompassNeedlePainter oldDelegate) => oldDelegate.locked != locked;
}
