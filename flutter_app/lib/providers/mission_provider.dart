import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/mission_waypoint.dart';
import '../models/flow_vector.dart';
import '../models/telemetry.dart';
import '../services/database_service.dart';
import '../services/demo_service.dart';
import '../services/river_router_service.dart';
import '../services/websocket_service.dart';
import 'boat_provider.dart';

enum MapInteractionMode {
  none,
  tapToNavigate,
  drawGridPolygon,
  drawGeofencePolygon,
}

enum MissionStatus {
  idle,
  running,
  paused,
  completed,
}

enum MapStyleMode {
  darkTrueColor,
  darkInverted,
  lightDaylight,
  satellite,
}

enum CoveragePatternMode {
  boustrophedon,
  perimeter,
}

class MissionProvider extends ChangeNotifier {
  MapInteractionMode _interactionMode = MapInteractionMode.none;
  MissionStatus _missionStatus = MissionStatus.idle;

  // Single Tap-to-Navigate Waypoint
  LatLng? _tapWaypoint;

  // Lawnmower Grid
  final List<LatLng> _gridPolygon = [];
  final List<MissionWaypoint> _lawnmowerWaypoints = [];
  int _currentWaypointIndex = 0;

  // Virtual Geofence Safe Zone
  final List<LatLng> _geofencePolygon = [];
  bool _geofenceBreached = false;
  bool _geofenceArmed = true;

  // Catamaran Hull & Conveyor Belt Swath Width (Meters) & Coverage Pattern
  double _boatWidthMeters = 0.85;
  double get boatWidthMeters => _boatWidthMeters;
  CoveragePatternMode _coveragePattern = CoveragePatternMode.boustrophedon;
  CoveragePatternMode get coveragePattern => _coveragePattern;

  MissionProvider() {
    _loadSavedSettings();
  }

  Future<void> reloadSavedSettings() => _loadSavedSettings();

  Future<void> _loadSavedSettings() async {
    try {
      final db = DatabaseService.instance;
      final savedWidth = await db.getSetting('boat_width');
      if (savedWidth != null) {
        final parsed = double.tryParse(savedWidth);
        if (parsed != null && parsed >= 0.2 && parsed <= 10.0) {
          _boatWidthMeters = parsed;
          if (_gridPolygon.length >= 3) {
            _generateLawnmowerGrid();
          }
        }
      }
      final savedMaxLimit = await db.getSetting('max_limit_enabled');
      if (savedMaxLimit != null) {
        _isMaxLimitEnabled = savedMaxLimit == 'true';
      }
      final savedMapStyle = await db.getSetting('map_style_mode');
      if (savedMapStyle != null) {
        final idx = int.tryParse(savedMapStyle);
        if (idx != null && idx >= 0 && idx < MapStyleMode.values.length) {
          _mapStyleMode = MapStyleMode.values[idx];
        }
      }
      final savedFollow = await db.getSetting('follow_boat');
      if (savedFollow != null) {
        _followBoat = savedFollow == 'true';
      }
      final savedGeofenceArmed = await db.getSetting('geofence_armed');
      if (savedGeofenceArmed != null) {
        _geofenceArmed = savedGeofenceArmed == 'true';
      }
      final savedHeatmap = await db.getSetting('show_heatmap');
      if (savedHeatmap != null) {
        _showHeatmap = savedHeatmap == 'true';
      }
      final savedFlow = await db.getSetting('show_flow_vectors');
      if (savedFlow != null) {
        _showFlowVectors = savedFlow == 'true';
      }
      final savedPnr = await db.getSetting('show_pnr_ring');
      if (savedPnr != null) {
        _showPnrRing = savedPnr == 'true';
      }
      final savedCompassAlways = await db.getSetting('always_show_compass');
      if (savedCompassAlways != null) {
        _alwaysShowCompass = savedCompassAlways == 'true';
      }
      final savedHighBrightness = await db.getSetting('high_brightness_mode');
      if (savedHighBrightness != null) {
        _highBrightnessMode = savedHighBrightness == 'true';
      }
      final savedPattern = await db.getSetting('coverage_pattern');
      if (savedPattern != null) {
        final idx = int.tryParse(savedPattern);
        if (idx != null && idx >= 0 && idx < CoveragePatternMode.values.length) {
          _coveragePattern = CoveragePatternMode.values[idx];
        }
      }
      final savedPoly = await db.getSetting('geofence_polygon');
      if (savedPoly != null && savedPoly.isNotEmpty) {
        final decoded = jsonDecode(savedPoly);
        if (decoded is List && decoded.length >= 3) {
          _geofencePolygon
            ..clear()
            ..addAll(decoded.whereType<List>().where((e) => e.length >= 2).map(
                  (e) => LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()),
                ));
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  void _saveGeofencePolygon() {
    if (_geofencePolygon.length < 3) {
      DatabaseService.instance.saveSetting('geofence_polygon', '[]');
      return;
    }
    final encoded = jsonEncode(
      _geofencePolygon.map((pt) => [pt.latitude, pt.longitude]).toList(),
    );
    DatabaseService.instance.saveSetting('geofence_polygon', encoded);
  }

  void setBoatWidthMeters(double width) {
    final clamped = width.clamp(0.20, 10.0);
    if ((_boatWidthMeters - clamped).abs() > 0.001) {
      _boatWidthMeters = clamped;
      DatabaseService.instance.saveSetting('boat_width', clamped.toStringAsFixed(2));
      if (_gridPolygon.length >= 3) {
        _generateLawnmowerGrid();
      }
      notifyListeners();
    }
  }

  void setCoveragePattern(CoveragePatternMode pattern) {
    if (_coveragePattern == pattern) return;
    _coveragePattern = pattern;
    DatabaseService.instance.saveSetting('coverage_pattern', pattern.index.toString());
    notifyListeners();
  }

  Future<bool> detectRiverAroundBoat(BoatProvider boat) async {
    final center = boat.hasLiveFeed ? LatLng(boat.telemetry.lat, boat.telemetry.lng) : kDefaultRiverCenter;
    final poly = await RiverRouterService.detectRiverAround(center);
    if (poly != null && poly.length >= 3) {
      _geofencePolygon.clear();
      _geofencePolygon.addAll(poly);
      _saveGeofencePolygon();
      forceSyncRthRoute(boat);
      notifyListeners();
      return true;
    }
    forceSyncRthRoute(boat);
    notifyListeners();
    return false;
  }

  // Map Display Preferences & Style
  MapStyleMode _mapStyleMode = MapStyleMode.darkTrueColor;
  bool _followBoat = true;
  bool _alwaysShowCompass = true;
  bool _lockMapToHeading = false;
  bool _highBrightnessMode = false;

  // Map Layers Visibility
  bool _showHeatmap = true;
  bool _showFlowVectors = true;
  bool _showPnrRing = true;

  // Cached Heatmap & Flow Vectors
  List<Map<String, dynamic>> _heatmapData = [];
  List<FlowVector> _flowVectors = [];

  // PNR Safety Warning
  bool _pnrWarningActive = false;

  // 100m Max Safety Limit Enforcement (Home-Screen-Only Toggle)
  bool _isMaxLimitEnabled = true;
  final double _maxDistMeters = 100.0;
  bool _atLimitAnchored = false;

  // Adaptive Route Sync Engine
  final List<LatLng> _waterBreadcrumbs = [];
  List<LatLng> _computedReverseRoute = [];
  String _rthSyncStatus = 'Standby';
  int _rthSeq = 1;
  DateTime _lastRouteComputeTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSyncTime = DateTime.fromMillisecondsSinceEpoch(0);
  LatLng? _lastComputePos;
  bool _wasWeakSignal = false;

  // Getters
  MapInteractionMode get interactionMode => _interactionMode;
  MissionStatus get missionStatus => _missionStatus;
  LatLng? get tapWaypoint => _tapWaypoint;
  List<LatLng> get gridPolygon => _gridPolygon;
  List<MissionWaypoint> get lawnmowerWaypoints => _lawnmowerWaypoints;
  int get currentWaypointIndex => _currentWaypointIndex;
  List<LatLng> get geofencePolygon => _geofencePolygon;
  bool get geofenceBreached => _geofenceBreached;
  bool get geofenceArmed => _geofenceArmed;
  MapStyleMode get mapStyleMode => _mapStyleMode;
  bool get isDarkMode => _mapStyleMode == MapStyleMode.darkTrueColor || _mapStyleMode == MapStyleMode.darkInverted;
  bool get followBoat => _followBoat;
  bool get alwaysShowCompass => _alwaysShowCompass;
  bool get lockMapToHeading => _lockMapToHeading;
  bool get highBrightnessMode => _highBrightnessMode;
  bool get isDrawing =>
      _interactionMode == MapInteractionMode.drawGridPolygon ||
      _interactionMode == MapInteractionMode.drawGeofencePolygon;
  int get activeDrawingPointsCount =>
      _interactionMode == MapInteractionMode.drawGridPolygon
          ? _gridPolygon.length
          : (_interactionMode == MapInteractionMode.drawGeofencePolygon
              ? _geofencePolygon.length
              : 0);
  bool get showHeatmap => _showHeatmap;
  bool get showFlowVectors => _showFlowVectors;
  bool get showPnrRing => _showPnrRing;
  List<Map<String, dynamic>> get heatmapData => _heatmapData;
  List<FlowVector> get flowVectors => _flowVectors;
  bool get pnrWarningActive => _pnrWarningActive;

  // Safety Limit & Adaptive Route Getters
  bool get isMaxLimitEnabled => _isMaxLimitEnabled;
  double get maxDistMeters => _maxDistMeters;
  List<LatLng> get computedReverseRoute => _computedReverseRoute;
  List<LatLng> get waterBreadcrumbs => _waterBreadcrumbs;
  String get rthSyncStatus => _rthSyncStatus;
  int get rthSeq => _rthSeq;

  void setInteractionMode(MapInteractionMode mode) {
    if (mode == MapInteractionMode.drawGridPolygon) {
      _gridPolygon.clear();
      _lawnmowerWaypoints.clear();
      _currentWaypointIndex = 0;
    } else if (mode == MapInteractionMode.drawGeofencePolygon) {
      _geofencePolygon.clear();
    }
    _interactionMode = mode;
    notifyListeners();
  }

  void setMapStyleMode(MapStyleMode mode) {
    _mapStyleMode = mode;
    DatabaseService.instance.saveSetting('map_style_mode', mode.index.toString());
    notifyListeners();
  }

  void cycleMapStyleMode() {
    switch (_mapStyleMode) {
      case MapStyleMode.darkTrueColor:
        _mapStyleMode = MapStyleMode.darkInverted;
        break;
      case MapStyleMode.darkInverted:
        _mapStyleMode = MapStyleMode.lightDaylight;
        break;
      case MapStyleMode.lightDaylight:
        _mapStyleMode = MapStyleMode.satellite;
        break;
      case MapStyleMode.satellite:
        _mapStyleMode = MapStyleMode.darkTrueColor;
        break;
    }
    DatabaseService.instance.saveSetting('map_style_mode', _mapStyleMode.index.toString());
    notifyListeners();
  }

  void toggleDarkMode() {
    if (isDarkMode) {
      _mapStyleMode = MapStyleMode.lightDaylight;
    } else {
      _mapStyleMode = MapStyleMode.darkTrueColor;
    }
    DatabaseService.instance.saveSetting('map_style_mode', _mapStyleMode.index.toString());
    notifyListeners();
  }

  void toggleFollowBoat() {
    _followBoat = !_followBoat;
    DatabaseService.instance.saveSetting('follow_boat', _followBoat.toString());
    notifyListeners();
  }

  void toggleAlwaysShowCompass(bool always) {
    _alwaysShowCompass = always;
    DatabaseService.instance.saveSetting('always_show_compass', always.toString());
    notifyListeners();
  }

  void setHighBrightnessMode(bool enabled) {
    if (_highBrightnessMode == enabled) return;
    _highBrightnessMode = enabled;
    DatabaseService.instance.saveSetting('high_brightness_mode', enabled.toString());
    notifyListeners();
  }

  void toggleHighBrightnessMode() => setHighBrightnessMode(!_highBrightnessMode);

  void toggleLockMapToHeading([bool? locked]) {
    _lockMapToHeading = locked ?? !_lockMapToHeading;
    notifyListeners();
  }

  void toggleGeofenceArmed([bool? armed]) {
    _geofenceArmed = armed ?? !_geofenceArmed;
    if (!_geofenceArmed) _geofenceBreached = false;
    DatabaseService.instance.saveSetting('geofence_armed', _geofenceArmed.toString());
    notifyListeners();
  }

  /// Strict Home-Screen-Only 100m Safety Limit Toggle
  void setMaxLimitEnabled(bool enabled, BoatProvider boat) {
    _isMaxLimitEnabled = enabled;
    DatabaseService.instance.saveSetting('max_limit_enabled', enabled.toString());
    if (!enabled) {
      _atLimitAnchored = false;
    }
    // Instantly notify ESP32 controller
    boat.setSafetyLimits(enabled: enabled, maxDistM: _maxDistMeters);
    notifyListeners();
  }

  void undoLastPoint() {
    if (_interactionMode == MapInteractionMode.drawGridPolygon && _gridPolygon.isNotEmpty) {
      _gridPolygon.removeLast();
      if (_gridPolygon.length >= 3) {
        _generateLawnmowerGrid();
      } else {
        _lawnmowerWaypoints.clear();
      }
      notifyListeners();
    } else if (_interactionMode == MapInteractionMode.drawGeofencePolygon && _geofencePolygon.isNotEmpty) {
      _geofencePolygon.removeLast();
      notifyListeners();
    }
  }

  void finishDrawing() {
    if (_interactionMode == MapInteractionMode.drawGridPolygon) {
      if (_gridPolygon.length >= 3) {
        _generateLawnmowerGrid();
      }
      _interactionMode = MapInteractionMode.none;
      notifyListeners();
    } else if (_interactionMode == MapInteractionMode.drawGeofencePolygon) {
      if (_geofencePolygon.length >= 3) {
        _geofenceArmed = true;
        DatabaseService.instance.saveSetting('geofence_armed', 'true');
      }
      _saveGeofencePolygon();
      _interactionMode = MapInteractionMode.none;
      notifyListeners();
    }
  }

  void cancelDrawing() {
    if (_interactionMode == MapInteractionMode.drawGridPolygon) {
      clearGrid();
    } else if (_interactionMode == MapInteractionMode.drawGeofencePolygon) {
      clearGeofence();
    }
    _interactionMode = MapInteractionMode.none;
    notifyListeners();
  }

  void toggleHeatmap(bool show) {
    _showHeatmap = show;
    DatabaseService.instance.saveSetting('show_heatmap', show.toString());
    if (show) loadHeatmapData();
    notifyListeners();
  }

  void toggleFlowVectors(bool show) {
    _showFlowVectors = show;
    DatabaseService.instance.saveSetting('show_flow_vectors', show.toString());
    if (show) loadFlowVectors();
    notifyListeners();
  }

  void togglePnrRing(bool show) {
    _showPnrRing = show;
    DatabaseService.instance.saveSetting('show_pnr_ring', show.toString());
    notifyListeners();
  }

  Future<void> loadHeatmapData() async {
    _heatmapData = await DatabaseService.instance.getHeatmapPoints();
    notifyListeners();
  }

  Future<void> loadFlowVectors() async {
    _flowVectors = await DatabaseService.instance.getAllFlowVectors();
    notifyListeners();
  }

  // Handle map tap depending on active mode
  void handleMapTap(LatLng point, BoatProvider boat) {
    switch (_interactionMode) {
      case MapInteractionMode.tapToNavigate:
        _tapWaypoint = point;
        boat.gotoWaypoint(point);
        _interactionMode = MapInteractionMode.none;
        notifyListeners();
        break;

      case MapInteractionMode.drawGridPolygon:
        _gridPolygon.add(point);
        if (_gridPolygon.length >= 3) {
          _generateLawnmowerGrid();
        }
        notifyListeners();
        break;

      case MapInteractionMode.drawGeofencePolygon:
        _geofencePolygon.add(point);
        notifyListeners();
        break;

      case MapInteractionMode.none:
        break;
    }
  }

  void clearGrid() {
    _gridPolygon.clear();
    _lawnmowerWaypoints.clear();
    _currentWaypointIndex = 0;
    notifyListeners();
  }

  void clearGeofence() {
    _geofencePolygon.clear();
    _geofenceBreached = false;
    _saveGeofencePolygon();
    notifyListeners();
  }

  void clearTapWaypoint() {
    _tapWaypoint = null;
    notifyListeners();
  }

  // Generate Lawnmower zig-zag sweep lines
  void _generateLawnmowerGrid() {
    _lawnmowerWaypoints.clear();
    if (_gridPolygon.length < 3) return;

    double minLat = 90.0, maxLat = -90.0;
    for (var p in _gridPolygon) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
    }

    double stepLat = _boatWidthMeters / 111139.0;
    final totalRows = ((maxLat - minLat) / stepLat).round();
    if (totalRows > 60) {
      stepLat = (maxLat - minLat) / 60.0;
    }

    bool leftToRight = true;
    int wpIndex = 1;

    for (double lat = minLat + stepLat / 2; lat <= maxLat; lat += stepLat) {
      final List<double> intersects = [];
      int j = _gridPolygon.length - 1;

      for (int i = 0; i < _gridPolygon.length; i++) {
        final p1 = _gridPolygon[i];
        final p2 = _gridPolygon[j];

        if ((p1.latitude < lat && p2.latitude >= lat) || (p2.latitude < lat && p1.latitude >= lat)) {
          final lng = p1.longitude + (lat - p1.latitude) / (p2.latitude - p1.latitude) * (p2.longitude - p1.longitude);
          intersects.add(lng);
        }
        j = i;
      }

      intersects.sort();

      for (int k = 0; k < intersects.length - 1; k += 2) {
        final lng1 = intersects[k];
        final lng2 = intersects[k + 1];

        if (leftToRight) {
          _lawnmowerWaypoints.add(MissionWaypoint(index: wpIndex++, point: LatLng(lat, lng1)));
          _lawnmowerWaypoints.add(MissionWaypoint(index: wpIndex++, point: LatLng(lat, lng2)));
        } else {
          _lawnmowerWaypoints.add(MissionWaypoint(index: wpIndex++, point: LatLng(lat, lng2)));
          _lawnmowerWaypoints.add(MissionWaypoint(index: wpIndex++, point: LatLng(lat, lng1)));
        }
      }

      leftToRight = !leftToRight;
    }

    notifyListeners();
  }

  // ====================================================================
  // MISSION EXECUTION ENGINE
  // ====================================================================
  bool canLaunchSweep(BoatProvider boat) =>
      boat.hasLiveFeed && boat.failingPreLaunchChecks.isEmpty && _lawnmowerWaypoints.isNotEmpty;

  void startMission(BoatProvider boat) {
    if (!canLaunchSweep(boat)) return;
    _missionStatus = MissionStatus.running;
    _currentWaypointIndex = 0;
    DatabaseService.instance.logOperatorAction(
      'START_SWEEP',
      'Coverage pattern started (${_lawnmowerWaypoints.length} waypoints, Width ${_boatWidthMeters.toStringAsFixed(2)} m)',
    );
    _dispatchNextWaypoint(boat);
    notifyListeners();
  }

  void pauseMission(BoatProvider boat) {
    _missionStatus = MissionStatus.paused;
    boat.setMode('LOITER');
    notifyListeners();
  }

  void resumeMission(BoatProvider boat) {
    _missionStatus = MissionStatus.running;
    _dispatchNextWaypoint(boat);
    notifyListeners();
  }

  void cancelMission(BoatProvider boat) {
    _missionStatus = MissionStatus.idle;
    _currentWaypointIndex = 0;
    boat.setMode('MANUAL');
    notifyListeners();
  }

  void _dispatchNextWaypoint(BoatProvider boat) {
    if (_currentWaypointIndex < _lawnmowerWaypoints.length) {
      final target = _lawnmowerWaypoints[_currentWaypointIndex];
      boat.gotoWaypoint(target.point);
    } else {
      _missionStatus = MissionStatus.completed;
      boat.setMode('ANCHOR');
    }
  }

  // ====================================================================
  // ADAPTIVE ROUTE SYNC & SAFETY LIMIT ENGINE
  // ====================================================================
  void checkMissionAndGeofence(TelemetryData telemetry, BoatProvider boat) {
    if (!telemetry.hasValidGpsCoord) return;
    final boatPos = LatLng(telemetry.lat, telemetry.lng);

    // 1. Record Outbound Water Breadcrumbs while moving
    if (boat.hasLiveFeed && telemetry.speed > 0.15) {
      if (_waterBreadcrumbs.isEmpty || _haversineMeters(_waterBreadcrumbs.last, boatPos) >= 3.0) {
        _waterBreadcrumbs.add(boatPos);
        if (_waterBreadcrumbs.length > 500) {
          _waterBreadcrumbs.removeAt(0);
        }
      }
    }

    // 2. Ray-Casting Geofence Check
    if (_geofenceArmed && _geofencePolygon.length >= 3) {
      final isInside = _isPointInPolygon(boatPos, _geofencePolygon);
      if (!isInside && !_geofenceBreached) {
        _geofenceBreached = true;
        boat.returnToHome();
        notifyListeners();
      } else if (isInside && _geofenceBreached) {
        _geofenceBreached = false;
        notifyListeners();
      }
    }

    // 3. 100m Safety Limit Enforcement & Boundary Proximity Ratio
    final distToHome = _haversineMeters(boatPos, boat.homeCoord);
    double distToPolygonEdge = 999.0;
    if (_geofenceArmed && _geofencePolygon.length >= 3) {
      distToPolygonEdge = _distanceToPolygonBoundary(boatPos, _geofencePolygon);
    }

    final polyRatio = (1.0 - (distToPolygonEdge / 25.0)).clamp(0.0, 1.0);
    final distRatio = _isMaxLimitEnabled
        ? max(distToHome / _maxDistMeters, polyRatio)
        : polyRatio;

    // Check signal health
    final bool weakSignal = boat.latencyMs > 250 ||
        (boat.connectionStatus != ConnectionStatus.connected && !boat.isDemoMode);

    // Check boundary breach / limit reached
    final bool atBoundary = (_isMaxLimitEnabled && distToHome >= _maxDistMeters) ||
        (_geofenceArmed && _geofencePolygon.length >= 3 && !_isPointInPolygon(boatPos, _geofencePolygon));

    if (atBoundary && boat.hasLiveFeed) {
      if (!_atLimitAnchored) {
        _atLimitAnchored = true;
        // Compute fresh route and flush to ESP32 immediately
        _recomputeReverseRoute(boatPos, boat.homeCoord);
        _rthSeq++;
        final esp32Route = RiverRouterService.clampForEsp32(_computedReverseRoute, maxPoints: RiverRouterService.kMaxRoutePoints);
        boat.syncRthRoute(_rthSeq, esp32Route);
        boat.setMode('ANCHOR');
        _lastSyncTime = DateTime.now();
        _rthSyncStatus = 'Return-home ready';
        notifyListeners();
      }
    } else {
      _atLimitAnchored = false;
    }

    // Determine adaptive compute and sync timings
    Duration computeInterval;
    Duration syncInterval;
    String stateLabel;

    if (weakSignal) {
      computeInterval = const Duration(seconds: 4);
      syncInterval = const Duration(seconds: 4);
      stateLabel = 'WEAK SIGNAL FLUSH';
    } else if (distRatio >= 0.75) {
      computeInterval = const Duration(seconds: 4);
      syncInterval = const Duration(seconds: 6);
      stateLabel = 'FAST SYNC (Near Limit)';
    } else {
      computeInterval = const Duration(seconds: 10);
      syncInterval = const Duration(seconds: 35);
      final elapsed = DateTime.now().difference(_lastSyncTime).inSeconds;
      stateLabel = 'SYNCED • ${elapsed}s ago';
    }

    final now = DateTime.now();

    // Check if continuous route recomputation is due (while moving or weak signal)
    final bool movedSignificantly = _lastComputePos == null || _haversineMeters(_lastComputePos!, boatPos) > 2.0;
    if (boat.hasLiveFeed && (telemetry.speed > 0.15 || movedSignificantly || weakSignal)) {
      if (now.difference(_lastRouteComputeTime) >= computeInterval) {
        _recomputeReverseRoute(boatPos, boat.homeCoord);
        _lastRouteComputeTime = now;
        _lastComputePos = boatPos;
      }
    }

    // Check if adaptive sync to ESP32 is due
    if (boat.hasLiveFeed) {
      final bool timeToSync = now.difference(_lastSyncTime) >= syncInterval;
      final bool weakSignalTrigger = weakSignal && !_wasWeakSignal;
      _wasWeakSignal = weakSignal;

      if (timeToSync || weakSignalTrigger) {
        if (_computedReverseRoute.isEmpty) {
          _recomputeReverseRoute(boatPos, boat.homeCoord);
        }
        _rthSeq++;
        final esp32Route = RiverRouterService.clampForEsp32(_computedReverseRoute, maxPoints: RiverRouterService.kMaxRoutePoints);
        boat.syncRthRoute(_rthSeq, esp32Route);
        _lastSyncTime = now;
        _rthSyncStatus = '$stateLabel (Seq #$_rthSeq, ${esp32Route.length} pts)';
        notifyListeners();
      }
    }

    // 4. Tap-To-Navigate Arrival Check (< 1.5m arrival)
    if (_tapWaypoint != null) {
      final tapDist = _haversineMeters(boatPos, _tapWaypoint!);
      if (tapDist <= 1.5) {
        _tapWaypoint = null;
        notifyListeners();
      }
    }

    // 5. Mission Waypoint Progression (< 1.5m arrival)
    if (_missionStatus == MissionStatus.running && _currentWaypointIndex < _lawnmowerWaypoints.length) {
      final currentTarget = _lawnmowerWaypoints[_currentWaypointIndex];
      final dist = _haversineMeters(boatPos, currentTarget.point);

      if (dist <= 1.5) {
        currentTarget.reached = true;
        _currentWaypointIndex++;
        _dispatchNextWaypoint(boat);
        notifyListeners();
      }
    }

    // 6. Point-of-No-Return (PNR) Safety Ring Check (live-gated — Part A4)
    if (boat.hasLiveFeed) {
      final safeReturnRadiusMeters = telemetry.estimatedRangeMeters / 2.0;
      final warning = distToHome >= (safeReturnRadiusMeters * 0.90);

      if (warning != _pnrWarningActive) {
        _pnrWarningActive = warning;
        notifyListeners();
      }
    }
  }

  void setComputedReverseRoute(List<LatLng> route) {
    _computedReverseRoute = List.from(route);
    _rthSyncStatus = 'SIMULATED ROUTE (${route.length} pts)';
    notifyListeners();
  }

  void _recomputeReverseRoute(LatLng boatPos, LatLng homePos) {
    _computedReverseRoute = RiverRouterService.computeWaterRoute(
      startBoat: boatPos,
      targetHome: homePos,
      waterBreadcrumbs: _waterBreadcrumbs,
      safePolygon: _geofencePolygon.length >= 3 ? _geofencePolygon : null,
    );
  }

  /// Manually triggers an immediate reverse-route compute and sync to ESP32
  void forceSyncRthRoute(BoatProvider boat) {
    final boatPos = LatLng(boat.telemetry.lat, boat.telemetry.lng);
    _recomputeReverseRoute(boatPos, boat.homeCoord);
    _rthSeq++;
    final esp32Route = RiverRouterService.clampForEsp32(_computedReverseRoute, maxPoints: RiverRouterService.kMaxRoutePoints);
    boat.syncRthRoute(_rthSeq, esp32Route);
    _lastSyncTime = DateTime.now();
    _rthSyncStatus = 'MANUAL SYNC (Seq #$_rthSeq, ${esp32Route.length} pts)';
    notifyListeners();
  }

  double _distanceToPolygonBoundary(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 2) return 999.0;
    double minD = double.infinity;
    int j = polygon.length - 1;
    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[j];
      final p2 = polygon[i];
      final d = _pointToSegmentDistanceMeters(point, p1, p2);
      if (d < minD) minD = d;
      j = i;
    }
    return minD;
  }

  double _pointToSegmentDistanceMeters(LatLng p, LatLng a, LatLng b) {
    final dAB = _haversineMeters(a, b);
    if (dAB < 0.1) return _haversineMeters(p, a);
    final dAP = _haversineMeters(a, p);
    final dBP = _haversineMeters(b, p);

    final latA = a.latitude, lngA = a.longitude;
    final latB = b.latitude, lngB = b.longitude;
    final latP = p.latitude, lngP = p.longitude;

    final dx = latB - latA;
    final dy = lngB - lngA;
    final t = ((latP - latA) * dx + (lngP - lngA) * dy) / (dx * dx + dy * dy);

    if (t <= 0.0) return dAP;
    if (t >= 1.0) return dBP;

    final proj = LatLng(latA + t * dx, lngA + t * dy);
    return _haversineMeters(p, proj);
  }

  // ====================================================================
  // RAY-CASTING POINT-IN-POLYGON ALGORITHM
  // ====================================================================
  bool _isPointInPolygon(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 3) return true;
    bool inside = false;
    int j = polygon.length - 1;

    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[i];
      final p2 = polygon[j];

      if (((p1.longitude > point.longitude) != (p2.longitude > point.longitude)) &&
          (point.latitude < (p2.latitude - p1.latitude) *
              (point.longitude - p1.longitude) /
              (p2.longitude - p1.longitude + 1e-12) + p1.latitude)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  double _haversineMeters(LatLng p1, LatLng p2) {
    const r = 6371000.0;
    final dLat = (p2.latitude - p1.latitude) * pi / 180.0;
    final dLon = (p2.longitude - p1.longitude) * pi / 180.0;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(p1.latitude * pi / 180.0) * cos(p2.latitude * pi / 180.0) *
        sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }
}
