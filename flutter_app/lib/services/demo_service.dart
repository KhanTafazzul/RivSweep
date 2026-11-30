import 'dart:async';
import 'dart:math';
import 'package:latlong2/latlong.dart';
import '../models/telemetry.dart';

const LatLng kDefaultRiverCenter = LatLng(26.8592, 80.9535);

class DemoService {
  Timer? _demoTimer;
  final StreamController<TelemetryData> _telemetryController = StreamController<TelemetryData>.broadcast();

  bool _isActive = false;
  double _lat = 26.85920;
  double _lng = 80.95350;
  double _yaw = 45.0;
  double _speed = 0.65;
  double _turbidity = 24.5;
  double _batteryPct = 94.5;
  double _batteryV = 12.3;
  double _driverTemp = 42.0;
  String _mode = 'MANUAL';
  int _conveyor = 1;
  bool _headlights = false;
  bool _drifting = false;

  // Route simulation sequence
  List<LatLng> _simulatedRoute = [];
  int _simulatedRouteIdx = 0;

  final Random _random = Random();

  bool get isActive => _isActive;
  Stream<TelemetryData> get telemetryStream => _telemetryController.stream;

  void setInitialLocation(double lat, double lng) {
    _lat = lat;
    _lng = lng;
  }

  void start() {
    if (_isActive) return;
    _isActive = true;

    _demoTimer?.cancel();
    _demoTimer = Timer.periodic(const Duration(milliseconds: 1000), (timer) {
      _tick();
    });
  }

  void stop() {
    _isActive = false;
    _demoTimer?.cancel();
    _demoTimer = null;
  }

  void setMode(String mode) {
    _mode = mode;
    if (mode == 'STOP') {
      _speed = 0.0;
      _conveyor = 0;
      _drifting = false;
    } else if (mode == 'MANUAL') {
      if (_speed == 0.0) _speed = 0.65;
    }
    _emitTelemetry();
  }

  void setConveyor(int state) {
    _conveyor = state;
    _emitTelemetry();
  }

  void setHeadlights(bool on) {
    _headlights = on;
    _emitTelemetry();
  }

  void setEco(bool on) {
    _emitTelemetry();
  }

  void simulateAlongRoute(List<LatLng> route, {double speed = 1.2}) {
    if (route.isEmpty) return;
    _simulatedRoute = List.from(route);
    _simulatedRouteIdx = 0;
    _lat = route.first.latitude;
    _lng = route.first.longitude;
    _mode = 'RTH';
    _speed = speed;
    if (!_isActive) start();
    _emitTelemetry();
  }

  void moveToward(double targetLat, double targetLng) {
    final dLat = targetLat - _lat;
    final dLng = targetLng - _lng;
    _yaw = (atan2(dLng, dLat) * 180.0 / pi + 360.0) % 360.0;
  }

  void _tick() {
    if (_mode == 'STOP') {
      _speed = 0.0;
      _drifting = false;
    } else if (_simulatedRoute.isNotEmpty && _simulatedRouteIdx < _simulatedRoute.length) {
      // Step along the simulated waypoint path
      final target = _simulatedRoute[_simulatedRouteIdx];
      final dLat = target.latitude - _lat;
      final dLng = target.longitude - _lng;
      final distMeters = sqrt(pow(dLat * 111139.0, 2) + pow(dLng * 111139.0 * cos(_lat * pi / 180.0), 2));

      _yaw = (atan2(dLng, dLat) * 180.0 / pi + 360.0) % 360.0;
      _speed = 1.15;

      if (distMeters <= 1.8) {
        _simulatedRouteIdx++;
        if (_simulatedRouteIdx >= _simulatedRoute.length) {
          // Reached end of route
          _lat = target.latitude;
          _lng = target.longitude;
          _mode = 'ANCHOR';
          _speed = 0.0;
          _simulatedRoute.clear();
        }
      } else {
        final stepMeters = min(_speed * 1.0, distMeters);
        final rad = _yaw * pi / 180.0;
        final stepLat = (stepMeters * cos(rad)) / 111139.0;
        final stepLng = (stepMeters * sin(rad)) / (111139.0 * cos(_lat * pi / 180.0));
        _lat += stepLat;
        _lng += stepLng;
      }
      _drifting = false;
    } else if (_mode == 'MANUAL' || _mode == 'GOTO' || _mode == 'RTH') {
      final rad = _yaw * pi / 180.0;
      // ~0.65 m/s step in lat/lng (1 deg lat ~= 111,139m)
      final stepMeters = _speed * 1.0;
      final stepLat = (stepMeters * cos(rad)) / 111139.0;
      final stepLng = (stepMeters * sin(rad)) / (111139.0 * cos(_lat * pi / 180.0));

      _lat += stepLat;
      _lng += stepLng;

      // Small jitter in speed and yaw along the river channel
      _speed = 0.60 + (_random.nextDouble() * 0.15);
      _yaw = (_yaw + (_random.nextDouble() * 4.0 - 2.0)) % 360.0;
      _drifting = false;
    } else if (_mode == 'ANCHOR') {
      _speed = 0.05;
      // Drift slightly in river current direction (South-East ~135 deg)
      const currentRad = 135.0 * pi / 180.0;
      const driftStep = 0.15 / 111139.0;
      _lat += driftStep * cos(currentRad);
      _lng += driftStep * sin(currentRad);
      _drifting = true;
    }

    // Turbidity fluctuates realistically
    _turbidity += (_random.nextDouble() * 2.0 - 1.0);
    _turbidity = _turbidity.clamp(12.0, 75.0);

    // Battery slowly drains
    _batteryPct -= 0.02;
    if (_batteryPct < 5.0) _batteryPct = 100.0;
    _batteryV = 10.5 + (_batteryPct / 100.0) * (12.6 - 10.5);

    // Heatsink temperature fluctuates around 43C
    _driverTemp += (_random.nextDouble() * 0.4 - 0.2);
    _driverTemp = _driverTemp.clamp(35.0, 72.0);

    _emitTelemetry();
  }

  void _emitTelemetry() {
    if (_telemetryController.isClosed) return;

    final telemetry = TelemetryData(
      lat: _lat,
      lng: _lng,
      gpsFix: true,
      yaw: double.parse(_yaw.toStringAsFixed(1)),
      speed: double.parse(_speed.toStringAsFixed(2)),
      turbidity: double.parse(_turbidity.toStringAsFixed(1)),
      batteryPct: double.parse(_batteryPct.toStringAsFixed(1)),
      batteryV: double.parse(_batteryV.toStringAsFixed(2)),
      driverTemp: double.parse(_driverTemp.toStringAsFixed(1)),
      thermalThrottle: _driverTemp > 70.0,
      headlights: _headlights,
      conveyor: _conveyor,
      mode: _mode,
      drifting: _drifting,
      jamClearing: false,
      trimL: 1.0,
      trimR: 1.0,
      timestamp: DateTime.now(),
      rthSeq: 1,
      rthStage: _mode == 'RTH' ? 'RIVER_ROUTE' : 'IDLE',
      rthWpIdx: _simulatedRouteIdx,
      rthWpTotal: _simulatedRoute.isNotEmpty ? _simulatedRoute.length : 3,
      distHome: 25.0,
      maxDistM: 100.0,
      limitEnabled: true,
      limitTriggered: false,
    );

    _telemetryController.add(telemetry);
  }

  void dispose() {
    stop();
    _telemetryController.close();
  }
}
