import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/telemetry.dart';
import '../models/flow_vector.dart';
import '../services/crypto_service.dart';
import '../services/websocket_service.dart';
import '../services/database_service.dart';
import '../services/demo_service.dart';
import '../services/device_location_service.dart';

class BoatProvider extends ChangeNotifier {
  final BoatCryptoService crypto = BoatCryptoService();
  late final BoatWebSocketService ws;
  final DemoService demo = DemoService();

  TelemetryData _telemetry = TelemetryData.initial();
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  bool _isDemoMode = false;
  bool _ecoMode = false;
  String _headlightMode = 'AUTO';

  // Motor Trim Calibration (-20% to +20%)
  // Balance offset: 0.0 means 1.0 / 1.0
  // Negative means left motor reduced, positive means right motor reduced
  double _trimBalance = 0.0; // range: -0.20 to +0.20

  // Motor PWM levels and speed limit
  int _leftMotorPwm = 0;
  int _rightMotorPwm = 0;
  double _speedLimit = 1.0; // 0.40 to 1.00 (40% to 100%)

  // Signal loss loiter countdown
  int _loiterSecondsLeft = 30;
  Timer? _loiterTimer;

  // Home GPS Coordinate (Defaults to Gomti River channel)
  LatLng _homeCoord = kDefaultRiverCenter;

  // River Flow Vector tracking
  DateTime? _driftStartTime;
  LatLng? _driftStartCoord;

  // Throttling for manual drive packets
  DateTime _lastDriveDispatch = DateTime.now();

  StreamSubscription? _wsTelemetrySub;
  StreamSubscription? _wsStatusSub;
  StreamSubscription? _demoTelemetrySub;

  BoatProvider() {
    ws = BoatWebSocketService(crypto);

    _wsStatusSub = ws.statusStream.listen((status) {
      _connectionStatus = status;
      notifyListeners();
    });

    _wsTelemetrySub = ws.telemetryStream.listen((data) {
      if (!_isDemoMode) {
        _onNewTelemetry(data);
      }
    });

    _demoTelemetrySub = demo.telemetryStream.listen((data) {
      if (_isDemoMode) {
        _onNewTelemetry(data);
      }
    });
  }

  // Getters
  TelemetryData get telemetry => _telemetry;
  ConnectionStatus get connectionStatus => _connectionStatus;
  bool get isConnected => _connectionStatus == ConnectionStatus.connected;
  bool get isDemoMode => _isDemoMode;
  bool get hasLiveFeed => isConnected || _isDemoMode;
  bool get ecoMode => _ecoMode;
  bool get isEcoMode => _ecoMode;
  String get headlightMode => _headlightMode;
  double get trimBalance => _trimBalance;
  LatLng get homeCoord => _homeCoord;
  bool get isEncrypted => crypto.isEnabled;

  double get trimLeftMultiplier => (1.0 + (_trimBalance < 0 ? _trimBalance : 0.0)).clamp(0.8, 1.2);
  double get trimRightMultiplier => (1.0 - (_trimBalance > 0 ? _trimBalance : 0.0)).clamp(0.8, 1.2);

  int get leftMotorPwm => _leftMotorPwm;
  int get rightMotorPwm => _rightMotorPwm;
  double get speedLimit => _speedLimit;
  int get latencyMs => _isDemoMode ? 24 : ws.latencyMs;
  int get loiterSecondsLeft => _loiterSecondsLeft;
  double get distanceToHomeMeters =>
      _haversineMeters(LatLng(_telemetry.lat, _telemetry.lng), _homeCoord);

  void setSpeedLimit(double limit) {
    _speedLimit = limit.clamp(0.40, 1.00);
    notifyListeners();
  }

  void toggleDemoMode(bool enable) {
    _isDemoMode = enable;
    if (enable) {
      ws.disconnect();
      final devCoord = DeviceLocationService.instance.currentCoord;
      if (devCoord != null) {
        // Position simulated boat ~20m offshore from operator's phone/laptop
        final offshoreBoat = LatLng(
          devCoord.latitude + 0.00015,
          devCoord.longitude + 0.00015,
        );
        _homeCoord = devCoord;
        demo.setInitialLocation(offshoreBoat.latitude, offshoreBoat.longitude);
      } else {
        _homeCoord = kDefaultRiverCenter;
        demo.setInitialLocation(kDefaultRiverCenter.latitude, kDefaultRiverCenter.longitude);
      }
      demo.start();
      _connectionStatus = ConnectionStatus.connected;
    } else {
      demo.stop();
      _connectionStatus = ws.status;
      ws.connect();
    }
    notifyListeners();
  }

  void toggleEncryption(bool enable) {
    crypto.setEnabled(enable);
    notifyListeners();
  }

  void setPreSharedKey(String key) {
    crypto.setKey(key);
    notifyListeners();
  }

  void connectWebSocket([String? host, int? port]) {
    if (host != null && port != null) {
      ws.configure(host: host, port: port);
    }
    if (!_isDemoMode) {
      ws.connect();
    }
  }

  void connect([String? host, int? port]) => connectWebSocket(host, port);

  void disconnectWebSocket() {
    if (!_isDemoMode) {
      ws.disconnect();
    }
  }

  void _onNewTelemetry(TelemetryData data) {
    _telemetry = data;

    // Handle LOITER mode countdown timer
    if (data.mode == 'LOITER') {
      _loiterTimer ??= Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_telemetry.mode == 'LOITER' && _loiterSecondsLeft > 0) {
          _loiterSecondsLeft--;
          notifyListeners();
        } else {
          _loiterTimer?.cancel();
          _loiterTimer = null;
        }
      });
    } else {
      _loiterTimer?.cancel();
      _loiterTimer = null;
      _loiterSecondsLeft = 30;
    }

    // Check drift tracking for River Flow Vector mapping
    _processDriftTracking(data);

    // Save to local SQLite database asynchronously
    DatabaseService.instance.logTelemetry(data);

    notifyListeners();
  }

  void _processDriftTracking(TelemetryData data) {
    if (data.mode == 'ANCHOR' && data.drifting) {
      if (_driftStartTime == null) {
        _driftStartTime = DateTime.now();
        _driftStartCoord = LatLng(data.lat, data.lng);
      } else {
        final elapsed = DateTime.now().difference(_driftStartTime!).inSeconds;
        if (elapsed >= 10 && _driftStartCoord != null) {
          final endCoord = LatLng(data.lat, data.lng);
          final dist = _haversineMeters(_driftStartCoord!, endCoord);
          final speed = dist / elapsed.toDouble();
          final bearing = _calculateBearing(_driftStartCoord!, endCoord);

          if (dist > 1.0) { // filter noise
            final vector = FlowVector(
              startPoint: _driftStartCoord!,
              endPoint: endCoord,
              speedMps: double.parse(speed.toStringAsFixed(2)),
              bearingDeg: double.parse(bearing.toStringAsFixed(1)),
              timestamp: DateTime.now(),
            );
            DatabaseService.instance.logFlowVector(vector);
          }

          // Reset window for next sample
          _driftStartTime = DateTime.now();
          _driftStartCoord = endCoord;
        }
      }
    } else {
      _driftStartTime = null;
      _driftStartCoord = null;
    }
  }

  // Commands to ESP32
  void sendManualDrive(double x, double y) {
    final now = DateTime.now();
    if (now.difference(_lastDriveDispatch).inMilliseconds < 80) return;
    _lastDriveDispatch = now;

    // Skid-steering differential drive mixing:
    final throttle = -y * 255.0 * _speedLimit;
    final turn = x * 255.0 * _speedLimit;

    int left = (throttle + turn).round().clamp(-255, 255);
    int right = (throttle - turn).round().clamp(-255, 255);

    if (throttle.abs() < 12 && turn.abs() < 12) {
      left = 0;
      right = 0;
    }

    _leftMotorPwm = left;
    _rightMotorPwm = right;

    if (_isDemoMode) {
      demo.setMode('MANUAL');
      notifyListeners();
      return;
    }

    ws.sendCommand({
      'cmd': 'manual',
      'left': left,
      'right': right,
    });
  }

  void cycleConveyor() {
    int nextState;
    if (_telemetry.conveyor == 1) {
      nextState = 0;
    } else if (_telemetry.conveyor == 0) {
      nextState = 1;
    } else {
      nextState = 0;
    }
    sendConveyor(nextState);
  }

  void toggleAnchor() {
    if (_telemetry.mode == 'ANCHOR') {
      setMode('MANUAL');
    } else {
      setMode('ANCHOR');
    }
  }

  void toggleStopStart({VoidCallback? onResumeMission, VoidCallback? onPauseMission}) {
    if (_telemetry.mode == 'STOP') {
      if (onResumeMission != null) {
        onResumeMission();
      } else {
        setMode('MANUAL');
      }
    } else {
      if (onPauseMission != null) {
        onPauseMission();
      }
      emergencyStop();
    }
  }

  void toggleRth() {
    if (_telemetry.mode == 'RTH') {
      setMode('MANUAL');
    } else {
      returnToHome();
    }
  }

  void sendConveyor(int state) {
    _telemetry = _telemetry.copyWith(conveyor: state);
    if (_isDemoMode) {
      demo.setConveyor(state);
      notifyListeners();
      return;
    }
    ws.sendCommand({'cmd': 'conveyor', 'state': state});
    notifyListeners();
  }

  void setMode(String mode) {
    _telemetry = _telemetry.copyWith(mode: mode);
    if (mode == 'STOP') {
      _telemetry = _telemetry.copyWith(speed: 0.0, conveyor: 0);
      _leftMotorPwm = 0;
      _rightMotorPwm = 0;
    }
    if (_isDemoMode) {
      demo.setMode(mode);
      notifyListeners();
      return;
    }
    ws.sendCommand({'cmd': 'mode', 'value': mode});
    notifyListeners();
  }

  void emergencyStop() {
    _telemetry = _telemetry.copyWith(
      mode: 'STOP',
      speed: 0.0,
      conveyor: 0,
    );
    _leftMotorPwm = 0;
    _rightMotorPwm = 0;
    if (_isDemoMode) {
      demo.setMode('STOP');
      demo.setConveyor(0);
    } else {
      ws.sendCommand({'cmd': 'mode', 'value': 'STOP'});
      ws.sendCommand({'cmd': 'conveyor', 'state': 0});
    }
    notifyListeners();
  }

  void returnToHome() {
    setMode('RTH');
  }

  void setHome(LatLng coord) {
    _homeCoord = coord;
    if (!_isDemoMode) {
      ws.sendCommand({'cmd': 'set_home', 'lat': coord.latitude, 'lng': coord.longitude});
    }
    notifyListeners();
  }

  void setHomeAtDevice() {
    final dev = DeviceLocationService.instance.currentCoord;
    if (dev != null) {
      setHome(dev);
    }
  }

  void setSafetyLimits({required bool enabled, double maxDistM = 100.0}) {
    if (!_isDemoMode) {
      ws.sendCommand({
        'cmd': 'set_limits',
        'enabled': enabled,
        'max_dist_m': maxDistM,
      });
    }
  }

  void syncRthRoute(int seq, List<LatLng> pts) {
    if (!_isDemoMode) {
      final formattedPts = pts
          .map((p) => [
                double.parse(p.latitude.toStringAsFixed(6)),
                double.parse(p.longitude.toStringAsFixed(6)),
              ])
          .toList();
      ws.sendCommand({
        'cmd': 'sync_rth_route',
        'seq': seq,
        'pts': formattedPts,
      });
    }
  }

  void gotoWaypoint(LatLng coord) {
    if (_isDemoMode) {
      demo.setMode('GOTO');
      demo.moveToward(coord.latitude, coord.longitude);
      return;
    }
    ws.sendCommand({'cmd': 'goto', 'lat': coord.latitude, 'lng': coord.longitude});
  }

  void setTrimBalance(double balance) {
    _trimBalance = balance.clamp(-0.20, 0.20);
    final left = trimLeftMultiplier;
    final right = trimRightMultiplier;

    if (!_isDemoMode) {
      ws.sendCommand({
        'cmd': 'set_trim',
        'left': double.parse(left.toStringAsFixed(2)),
        'right': double.parse(right.toStringAsFixed(2)),
      });
    }
    notifyListeners();
  }

  void resetTrim() {
    setTrimBalance(0.0);
  }

  void setHeadlights(String mode) {
    _headlightMode = mode;
    _telemetry = _telemetry.copyWith(headlights: mode == 'ON');
    if (_isDemoMode) {
      demo.setHeadlights(mode == 'ON');
    } else {
      ws.sendCommand({'cmd': 'headlights', 'mode': mode});
    }
    notifyListeners();
  }

  void cycleHeadlightMode() {
    if (_headlightMode == 'AUTO') {
      setHeadlights('ON');
    } else if (_headlightMode == 'ON') {
      setHeadlights('OFF');
    } else {
      setHeadlights('AUTO');
    }
  }

  void toggleEcoMode() {
    _ecoMode = !_ecoMode;
    if (_isDemoMode) {
      demo.setEco(_ecoMode);
    } else {
      ws.sendCommand({'cmd': 'eco', 'enabled': _ecoMode});
    }
    notifyListeners();
  }

  // Geodetic Helpers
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

  double _calculateBearing(LatLng p1, LatLng p2) {
    final lat1 = p1.latitude * pi / 180.0;
    final lat2 = p2.latitude * pi / 180.0;
    final dLon = (p2.longitude - p1.longitude) * pi / 180.0;

    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    final bearing = atan2(y, x) * 180.0 / pi;
    return (bearing + 360.0) % 360.0;
  }

  @override
  void dispose() {
    _wsTelemetrySub?.cancel();
    _wsStatusSub?.cancel();
    _demoTelemetrySub?.cancel();
    ws.dispose();
    demo.dispose();
    super.dispose();
  }
}
