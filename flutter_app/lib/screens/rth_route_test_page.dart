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
import '../theme/rivsweep_theme.dart';
import '../widgets/catamaran_marker.dart';
import '../widgets/liquid_glass.dart';

/// RTH Route Simulator Page.
class RthRouteTestPage extends StatefulWidget {
  const RthRouteTestPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const RthRouteTestPage());
  }

  @override
  State<RthRouteTestPage> createState() => _RthRouteTestPageState();
}

class _RthRouteTestPageState extends State<RthRouteTestPage> {
  final MapController _mapController = MapController();
  LatLng? _homePoint;
  LatLng? _boatPoint;
  List<LatLng> _routePoints = [];
  bool _isJsonExpanded = false;

  void _handleMapTap(LatLng point, MissionProvider mission) {
    setState(() {
      if (_homePoint == null) {
        _homePoint = point;
        _boatPoint = null;
        _routePoints = [];
      } else if (_boatPoint == null) {
        _boatPoint = point;
        _routePoints = RiverRouterService.computeWaterRoute(
          startBoat: _boatPoint!,
          targetHome: _homePoint!,
          waterBreadcrumbs: mission.waterBreadcrumbs,
          safePolygon: mission.geofencePolygon.length >= 3 ? mission.geofencePolygon : null,
        );
      } else {
        _homePoint = point;
        _boatPoint = null;
        _routePoints = [];
      }
    });

    if (_homePoint != null &&
        _boatPoint != null &&
        mission.geofencePolygon.length < 3 &&
        _routePoints.length <= 2) {
      final midLat = (_homePoint!.latitude + _boatPoint!.latitude) / 2.0;
      final midLng = (_homePoint!.longitude + _boatPoint!.longitude) / 2.0;
      final tappedBoat = _boatPoint!;
      final tappedHome = _homePoint!;
      RiverRouterService.detectRiverAround(LatLng(midLat, midLng)).then((poly) {
        if (!mounted || poly == null || _boatPoint != tappedBoat || _homePoint != tappedHome) {
          return;
        }
        setState(() {
          _routePoints = RiverRouterService.computeWaterRoute(
            startBoat: tappedBoat,
            targetHome: tappedHome,
            waterBreadcrumbs: mission.waterBreadcrumbs,
            safePolygon: poly,
          );
        });
      });
    }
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
    final esp32Pts = RiverRouterService.clampForEsp32(
      _routePoints,
      maxPoints: RiverRouterService.kMaxRoutePoints,
    );
    final pts = esp32Pts
        .map((p) => [
              double.parse(p.latitude.toStringAsFixed(6)),
              double.parse(p.longitude.toStringAsFixed(6)),
            ])
        .toList();

    return const JsonEncoder.withIndent('  ').convert({
      'cmd': 'sync_rth_route',
      'seq': seq,
      'pts': pts,
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final screenSize = MediaQuery.of(context).size;
    final isDesktopOrTablet = screenSize.width >= 720;

    final initialCenter = _homePoint ??
        _boatPoint ??
        (boat.hasLiveFeed ? LatLng(boat.telemetry.lat, boat.telemetry.lng) : kDefaultRiverCenter);

    final totalDist = _computeTotalDistance();
    final jsonString = _generateJsonPayload(mission.rthSeq + 1);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: p.canvasBg.withOpacity(0.28),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktopOrTablet ? 18 : 10,
              vertical: isDesktopOrTablet ? 14 : 10,
            ),
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Top Header
                  Row(
                    children: [
                      LiquidGlassLens(
                        variant: LiquidGlassVariant.crystalOrb,
                        width: 42,
                        height: 42,
                        borderRadius: BorderRadius.circular(12),
                        accentColor: p.infoBlue,
                        child: Center(
                          child: Icon(Icons.alt_route_rounded, color: p.infoBlueText, size: 20),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RTH route simulator',
                              style: p.titleScreen,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Tap twice on the river to simulate inner-bend return routes',
                              style: p.secondary,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_homePoint != null || _boatPoint != null) ...[
                        LiquidGlassButton(
                          height: 40,
                          onTap: _resetPoints,
                          borderRadius: BorderRadius.circular(12),
                          borderColor: p.warnAmber.withOpacity(0.65),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.refresh_rounded, size: 16, color: p.warnAmberText),
                              const SizedBox(width: 6),
                              Text('Reset points', style: p.pill.copyWith(color: p.warnAmberText)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      LiquidGlassOrb(
                        size: 48,
                        onTap: () => Navigator.of(context).pop(),
                        tooltip: 'Close RTH route simulator',
                        child: Icon(Icons.close_rounded, color: p.textSecondary, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Step Banner
                  _buildStepBanner(p),
                  const SizedBox(height: 12),

                  // Responsive Map + ESP32 Payload Panel
                  Expanded(
                    child: isDesktopOrTablet
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 62, child: _buildMapCanvas(p, mission, initialCenter)),
                              const SizedBox(width: 14),
                              Expanded(flex: 38, child: _buildPayloadPanel(p, boat, mission, totalDist, jsonString)),
                            ],
                          )
                        : Column(
                            children: [
                              Expanded(flex: 52, child: _buildMapCanvas(p, mission, initialCenter)),
                              const SizedBox(height: 10),
                              Expanded(flex: 48, child: _buildPayloadPanel(p, boat, mission, totalDist, jsonString)),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepBanner(RivSweepPalette p) {
    final String stepText;
    final Color stepColor;
    final IconData stepIcon;

    if (_homePoint == null) {
      stepText = 'Step 1: Tap the river to place the home point';
      stepColor = p.infoBlueText;
      stepIcon = Icons.home_work_rounded;
    } else if (_boatPoint == null) {
      stepText = 'Step 2: Tap a second river point to place the boat and compute the return route';
      stepColor = p.warnAmberText;
      stepIcon = Icons.directions_boat_rounded;
    } else {
      stepText = 'Route ready: inspect waypoints, sync to boat, or simulate on the map';
      stepColor = p.safeGreenText;
      stepIcon = Icons.check_circle_outline_rounded;
    }

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(14),
      accentColor: stepColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(stepIcon, size: 18, color: stepColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              stepText,
              style: p.secondary.copyWith(color: stepColor, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCanvas(RivSweepPalette p, MissionProvider mission, LatLng center) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Container(
              color: p.offlineMapBg,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 18.0,
                  backgroundColor: p.offlineMapBg,
                  maxZoom: 20.0,
                  minZoom: 6.0,
                  onTap: (tapPosition, point) => _handleMapTap(point, mission),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.falix.river_boat_controller',
                  ),
                  if (_routePoints.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _routePoints,
                          strokeWidth: 7.0,
                          color: p.infoBlue.withOpacity(0.24),
                        ),
                        Polyline(
                          points: _routePoints,
                          strokeWidth: 4.5,
                          color: p.infoBlue,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (_homePoint != null)
                        Marker(
                          point: _homePoint!,
                          width: 44,
                          height: 44,
                          child: const HomeDockPadMarker(size: 34),
                        ),
                      if (_boatPoint != null)
                        Marker(
                          point: _boatPoint!,
                          width: 100,
                          height: 110,
                          child: const CatamaranMapMarker(
                            size: 42,
                            yaw: 0.0,
                            mode: 'MANUAL',
                            showRadarCone: false,
                          ),
                        ),
                      if (_routePoints.length > 2)
                        for (int i = 1; i < _routePoints.length - 1; i++)
                          Marker(
                            point: _routePoints[i],
                            width: 14,
                            height: 14,
                            child: Center(
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: p.infoBlue,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Positioned(
            left: 12,
            bottom: 12,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.crystalOrb,
              borderRadius: BorderRadius.circular(12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('Tap map to place or adjust points', style: p.mapLabel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPayloadPanel(
    RivSweepPalette p,
    BoatProvider boat,
    MissionProvider mission,
    double totalDist,
    String jsonString,
  ) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('ESP32 ROUTE PAYLOAD', style: p.sectionLabel, overflow: TextOverflow.ellipsis),
              ),
              Text(
                '${_routePoints.length} WPs • ${totalDist.toStringAsFixed(1)} m',
                style: p.telemetryValue.copyWith(color: p.safeGreenText),
              ),
            ],
          ),
          const SizedBox(height: 10),

          Expanded(
            child: _routePoints.isEmpty
                ? Center(
                    child: Text(
                      'Tap twice on the river map to generate route waypoints.',
                      style: p.secondary,
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: _routePoints.length,
                    itemBuilder: (context, idx) {
                      final pt = _routePoints[idx];
                      final isFirst = idx == 0;
                      final isLast = idx == _routePoints.length - 1;
                      final label = isFirst ? 'Boat (start)' : (isLast ? 'Home (end)' : 'WP $idx');
                      final color = isFirst
                          ? p.warnAmberText
                          : (isLast ? p.infoBlueText : p.textSecondary);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: p.neutralGreyFill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.rimLightEdge),
                        ),
                        child: Row(
                          children: [
                            Text(label, style: p.secondary.copyWith(color: color)),
                            const Spacer(),
                            Text(
                              '${pt.latitude.toStringAsFixed(6)}, ${pt.longitude.toStringAsFixed(6)}',
                              style: p.logTime.copyWith(color: p.textPrimary),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),

          LiquidGlassButton(
            height: 36,
            borderRadius: BorderRadius.circular(10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            onTap: () => setState(() => _isJsonExpanded = !_isJsonExpanded),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isJsonExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: p.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  _isJsonExpanded ? 'Hide JSON payload' : 'View JSON payload',
                  style: p.secondary,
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
                color: p.neutralGreyFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.rimLightEdge),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  jsonString,
                  style: p.logTime.copyWith(color: p.safeGreenText),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: LiquidGlassButton(
                  height: 46,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: _routePoints.length >= 2 ? p.infoBlue : p.rimLightEdge,
                  backgroundColor: p.infoBlueFill,
                  isDisabled: _routePoints.length < 2,
                  onTap: _routePoints.length >= 2
                      ? () {
                          HapticFeedback.mediumImpact();
                          final esp32Route = RiverRouterService.clampForEsp32(
                            _routePoints,
                            maxPoints: RiverRouterService.kMaxRoutePoints,
                          );
                          boat.syncRthRoute(mission.rthSeq + 1, esp32Route);
                          LiquidGlassToast.show(
                            context,
                            'Sent ${esp32Route.length} river waypoints to RivSweep',
                            icon: Icons.send_rounded,
                            accentColor: p.infoBlue,
                          );
                        }
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.send_rounded, size: 16, color: p.infoBlueText),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('Send to boat', style: p.button, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LiquidGlassButton(
                  height: 46,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: _routePoints.length >= 2 ? p.safeGreen : p.rimLightEdge,
                  backgroundColor: p.safeGreenFill,
                  isDisabled: _routePoints.length < 2,
                  onTap: _routePoints.length >= 2
                      ? () {
                          HapticFeedback.heavyImpact();
                          boat.setHome(_homePoint!);
                          mission.setComputedReverseRoute(_routePoints);
                          if (!boat.isDemoMode) {
                            boat.toggleDemoMode(true);
                          }
                          boat.demo.simulateAlongRoute(_routePoints);
                          boat.setMode('RTH');
                          Navigator.of(context).pop();
                          LiquidGlassToast.show(
                            context,
                            'Simulating RTH route on main map',
                            icon: Icons.play_arrow_rounded,
                            accentColor: p.safeGreen,
                          );
                        }
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_arrow_rounded, size: 18, color: p.safeGreenText),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('Simulate on map', style: p.button, overflow: TextOverflow.ellipsis),
                      ),
                    ],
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
