import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

import '../models/telemetry.dart';
import '../models/flow_vector.dart';
import '../services/board_detector_service.dart';
import '../services/compass_heading_service.dart';
import '../services/crypto_service.dart';
import '../services/github_release_service.dart';
import '../services/serial_service.dart';
import '../services/usb_flash_service.dart';
import '../services/websocket_service.dart';
import '../services/wifi_ssid_service.dart';
import '../services/database_service.dart';
import '../services/demo_service.dart';
import '../services/device_location_service.dart';

class BoatProvider extends ChangeNotifier {
  static const int kTelemetryFreshMaxMs = 2000;
  static const int kDeadmanTimeoutMs = 500;
  static const int kArmIdleDisarmSeconds = 60;

  final BoatCryptoService crypto = BoatCryptoService();
  late final BoatWebSocketService ws;
  final DemoService demo = DemoService();
  DateTime Function() _clock;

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

  // Boat Identity & NVS Configuration (Multi-Boat Fleet & SoftAP)
  String _boatName = 'RivSweep-01';
  String _softApSsid = 'RiverBoat_Network';
  // Empty by default until provisioned per boat or loaded from local NVS setup (Part F2)
  String _softApPass = '';
  int _usbBoatCounter = 1;

  // Safety, Telemetry Freshness, ARM & Dead-Man Watchdogs (Parts A1, A2, A3, B1, B5)
  bool _hasReceivedLiveTelemetry = false;
  bool _hasLiveFirmwareRead = false;
  DateTime? _lastTelemetryAt;
  bool _isArmed = false;
  DateTime? _lastArmedActivityAt;
  bool _joystickStreamActive = false;
  DateTime? _lastJoystickUpdateAt;
  String? _deadmanWarning;
  String? _detectedWifiSsid;
  String? _connectionError;
  Timer? _safetyWatchdogTimer;

  // Compass / Heading Fusion State (Part D)
  LatLng? _prevHeadingCoord;
  LatLng? _lastValidBoatCoord;
  double? _gpsCourseDeg;
  double? _smoothedHeadingDeg;
  DateTime? _lastHeadingSampleAt;

  // Owner Contact Profile (Added While Flashing -> Display Triple-Tap About Page)
  String _ownerName = 'RivSweep Operator';
  String _ownerMobile = '';
  String _ownerWhatsapp = '';
  String _ownerInstagram = '';
  String _ownerEmail = '';
  Esp32HardwareTarget _hardwareTarget = Esp32HardwareTarget.standard;
  Esp32DisplayProfile _displayProfile = Esp32DisplayProfile.auto;

  // Dual Transport State (USB Serial + Wi-Fi WebSocket)
  bool _isUsbConnected = false;
  bool _isOneClickConnecting = false;
  String _oneClickStatusText = '';

  // Signal loss loiter countdown
  int _loiterSecondsLeft = 30;
  Timer? _loiterTimer;

  // Home GPS Coordinate (Defaults to Gomti River channel)
  LatLng _homeCoord = kDefaultRiverCenter;

  // River Flow Vector tracking
  DateTime? _driftStartTime;
  LatLng? _driftStartCoord;

  // Throttling for manual drive packets
  DateTime _lastDriveDispatch = DateTime.fromMillisecondsSinceEpoch(0);

  StreamSubscription? _wsTelemetrySub;
  StreamSubscription? _wsStatusSub;
  StreamSubscription? _demoTelemetrySub;
  StreamSubscription? _serialTelemetrySub;
  StreamSubscription? _serialConnSub;
  VoidCallback? _usbPortListener;

  BoatProvider({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    ws = BoatWebSocketService(crypto);
    _loadSavedBoatConfig();
    _safetyWatchdogTimer = Timer.periodic(const Duration(milliseconds: 150), (_) => runSafetyWatchdogTick());

    _wsStatusSub = ws.statusStream.listen((status) {
      if (_isDemoMode) return;
      _connectionStatus = status;
      if (status == ConnectionStatus.connected && _boatName.isNotEmpty) {
        _isOneClickConnecting = false;
        _oneClickStatusText = '';
        _connectionError = null;
        ws.sendCommand({'cmd': 'set_boat_name', 'boat_name': _boatName});
      } else if (status == ConnectionStatus.lost || status == ConnectionStatus.disconnected) {
        _isOneClickConnecting = false;
        _oneClickStatusText = '';
        if (ws.lastError != null) {
          _connectionError = ws.lastError;
        }
        if (_isArmed) {
          disarm(reason: 'Link disconnected');
        }
      }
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

    _serialTelemetrySub = BoatSerialService.instance.telemetryStream.listen((data) {
      if (!_isDemoMode) {
        if (!_isUsbConnected) {
          _isUsbConnected = true;
        }
        if (_connectionStatus != ConnectionStatus.connected) {
          _connectionStatus = ConnectionStatus.connected;
        }
        _onNewTelemetry(data);
      }
    });

    _serialConnSub = BoatSerialService.instance.connectionStream.listen((open) {
      if (_isUsbConnected != open) {
        _isUsbConnected = open;
        if (!open && ws.status != ConnectionStatus.connected && _connectionStatus == ConnectionStatus.connected) {
          _connectionStatus = _hasReceivedLiveTelemetry ? ConnectionStatus.lost : ConnectionStatus.disconnected;
          if (_isArmed) disarm(reason: 'USB cable disconnected');
        }
        notifyListeners();
      }
    });

    _usbPortListener = () => notifyListeners();
    UsbFlashService.instance.activePortNotifier.addListener(_usbPortListener!);
    BoardDetectorService.instance.detectedBoardNotifier.addListener(_usbPortListener!);
    BoardDetectorService.instance.startWatching();
  }

  // Getters
  TelemetryData get telemetry => _telemetry;
  ConnectionStatus get connectionStatus => _connectionStatus;
  bool get isConnected => _connectionStatus == ConnectionStatus.connected;
  bool get isUsbConnected => _isUsbConnected && BoatSerialService.instance.isOpen;
  bool get isOneClickConnecting => _isOneClickConnecting;
  String get oneClickStatusText => _oneClickStatusText;
  bool get isDemoMode => _isDemoMode;
  Duration? get telemetryAge => _lastTelemetryAt == null ? null : _clock().difference(_lastTelemetryAt!);
  bool get isTelemetryFresh =>
      _lastTelemetryAt != null && _clock().difference(_lastTelemetryAt!).inMilliseconds < kTelemetryFreshMaxMs;
  bool get hasReceivedTelemetry => _hasReceivedLiveTelemetry;
  bool get hasLiveFirmwareRead => !_isDemoMode && _hasLiveFirmwareRead && (isConnected || isUsbConnected);
  String? get installedFirmwareVersion =>
      hasLiveFirmwareRead && _telemetry.fwVer.trim().isNotEmpty ? _telemetry.fwVer.trim() : null;
  bool get hasLiveFeed => (_isDemoMode || isConnected || isUsbConnected) && isTelemetryFresh;
  bool get areDriveControlsEnabled => hasLiveFeed;
  bool get isArmed => _isArmed && hasLiveFeed;
  String? get deadmanWarning => _deadmanWarning;
  String? get detectedWifiSsid => _detectedWifiSsid;
  String? get connectionError => _connectionError;
  bool get isOnBoatWifi => WifiSsidService.matchesBoatWifi(_detectedWifiSsid, _softApSsid);
  bool get canStartWifiConnect => isOnBoatWifi || isUsbConnected || _isDemoMode;

  /// One-line safety reason whenever DRIVE / hardware controls are gated (Part A1).
  String? get controlDisabledReason {
    if (_connectionStatus == ConnectionStatus.disconnected ||
        _connectionStatus == ConnectionStatus.searching ||
        _connectionStatus == ConnectionStatus.connecting) {
      if (!isUsbConnected && !_isDemoMode) return 'Not connected';
    }
    if (_connectionStatus == ConnectionStatus.lost ||
        (_hasReceivedLiveTelemetry && !isTelemetryFresh)) {
      return 'Telemetry stale';
    }
    if (!hasLiveFeed) return 'Not connected';
    return null;
  }

  /// Last known age string displayed beside greyed marker / stale stick (Part B3, D7).
  String get lastSeenAgeText => _lastTelemetryAt == null
      ? 'unknown'
      : CompassHeadingMath.formatAge(telemetryAge ?? Duration.zero);

  /// Safe-state check for RTH route tester (Part A7).
  bool get isSafeForRouteTest =>
      hasLiveFeed &&
      !_isArmed &&
      _telemetry.speed < 0.25 &&
      _telemetry.mode != 'RTH' &&
      _telemetry.mode != 'STOP';

  String? get routeTestDisabledReason {
    final baseReason = controlDisabledReason;
    if (baseReason != null) return baseReason;
    if (_isArmed) return 'Disarm motors first';
    if (_telemetry.speed >= 0.25) return 'Stop boat before testing';
    if (_telemetry.mode == 'RTH') return 'Cancel active RTH first';
    if (_telemetry.mode == 'STOP') return 'Clear E-STOP before testing';
    return null;
  }

  /// Pre-launch boat readiness check summary (Part B4).
  List<String> get failingPreLaunchChecks {
    final checks = <String>[];
    if (!hasLiveFeed || !_telemetry.gpsFix) checks.add('GPS');
    if (!hasLiveFeed || !_telemetry.imuOk) checks.add('IMU');
    if (!hasLiveFeed || !_telemetry.battOk || _telemetry.batteryPct <= 25.0) checks.add('Battery');
    if (hasLiveFeed && _telemetry.tempOk && _telemetry.driverTemp > 70.0) checks.add('Motor Temp');
    return checks;
  }

  /// Effective map coordinate for RivSweep marker & camera follow.
  /// Never jumps to (0.0, 0.0) ocean when connected without a GPS fix.
  LatLng get effectiveBoatMapPos {
    if (_telemetry.hasValidGpsCoord) {
      return LatLng(_telemetry.lat, _telemetry.lng);
    }
    return _lastValidBoatCoord ?? DeviceLocationService.instance.currentCoord ?? _homeCoord;
  }

  bool get isHeadingAvailable =>
      !hasLiveFeed ||
      _telemetry.imuOk ||
      (_telemetry.hasValidGpsCoord && _telemetry.speed > CompassHeadingMath.gpsBlendSpeedThresholdMps);

  String get preLaunchSummaryText {
    final fails = failingPreLaunchChecks;
    if (fails.isEmpty) return 'All pre-launch checks passing';
    return '${fails.length} ${fails.length == 1 ? 'check' : 'checks'} failing: ${fails.join(', ')}';
  }

  String get activeTransportLabel => _isDemoMode
      ? 'DEMO'
      : (isConnected ? 'WI-FI' : (isUsbConnected ? 'USB' : 'OFFLINE'));
  bool get ecoMode => _ecoMode;
  bool get isEcoMode => _ecoMode;
  String get headlightMode => _headlightMode;
  double get trimBalance => _trimBalance;
  LatLng get homeCoord => _homeCoord;
  bool get isEncrypted => crypto.isEnabled;
  String get ownerName => _ownerName;
  String get ownerMobile => _ownerMobile;
  String get ownerWhatsapp => _ownerWhatsapp;
  String get ownerInstagram => _ownerInstagram;
  String get ownerEmail => _ownerEmail;
  Esp32HardwareTarget get hardwareTarget => _hardwareTarget;
  Esp32DisplayProfile get displayProfile => _displayProfile;

  double get trimLeftMultiplier => (1.0 + (_trimBalance < 0 ? _trimBalance : 0.0)).clamp(0.8, 1.2);
  double get trimRightMultiplier => (1.0 - (_trimBalance > 0 ? _trimBalance : 0.0)).clamp(0.8, 1.2);

  int get leftMotorPwm => _leftMotorPwm;
  int get rightMotorPwm => _rightMotorPwm;
  double get speedLimit => _speedLimit;
  String get boatName => _boatName;
  String get softApSsid => _softApSsid;
  String get softApPass => _softApPass;
  int get usbBoatCounter => _usbBoatCounter;
  String get nextAutoBoatName => 'RivSweep-${_usbBoatCounter.toString().padLeft(2, '0')}';
  int get latencyMs => _isDemoMode ? 24 : ws.latencyMs;
  int get loiterSecondsLeft => _loiterSecondsLeft;
  double get distanceToHomeMeters {
    if (!_telemetry.hasValidGpsCoord) return 0.0;
    return _haversineMeters(LatLng(_telemetry.lat, _telemetry.lng), _homeCoord);
  }

  Future<void> reloadSavedSettings() => _loadSavedBoatConfig();

  Future<void> _loadSavedBoatConfig() async {
    try {
      final db = DatabaseService.instance;
      final savedName = await db.getSetting('boat_name');
      final savedSsid = await db.getSetting('softap_ssid');
      final savedPass = await db.getSetting('softap_pass');
      final savedCounter = await db.getSetting('usb_boat_counter');
      final savedHost = await db.getSetting('ws_host');
      final savedPort = await db.getSetting('ws_port');
      final savedAesEnabled = await db.getSetting('aes_enabled');
      final savedPsk = await db.getSetting('aes_psk');
      final savedSpeedLimit = await db.getSetting('speed_limit');
      final savedTrim = await db.getSetting('trim_balance');
      final savedEco = await db.getSetting('eco_mode');
      final savedHeadlights = await db.getSetting('headlight_mode');
      final savedHomeLat = await db.getSetting('home_lat');
      final savedHomeLng = await db.getSetting('home_lng');
      final savedOwnerName = await db.getSetting('owner_name');
      final savedOwnerMobile = await db.getSetting('owner_mobile');
      final savedOwnerWa = await db.getSetting('owner_whatsapp');
      final savedOwnerIg = await db.getSetting('owner_instagram');
      final savedOwnerEmail = await db.getSetting('owner_email');
      final savedHwTarget = await db.getSetting('esp32_hw_target');
      final savedDisplayProfile = await db.getSetting('esp32_display_profile');

      if (savedOwnerName != null && savedOwnerName.trim().isNotEmpty) {
        _ownerName = savedOwnerName.trim();
      }
      if (savedOwnerMobile != null) _ownerMobile = savedOwnerMobile.trim();
      if (savedOwnerWa != null) _ownerWhatsapp = savedOwnerWa.trim();
      if (savedOwnerIg != null) _ownerInstagram = savedOwnerIg.trim();
      if (savedOwnerEmail != null) _ownerEmail = savedOwnerEmail.trim();
      if (savedHwTarget != null) {
        final idx = int.tryParse(savedHwTarget);
        if (idx != null && idx >= 0 && idx < Esp32HardwareTarget.values.length) {
          _hardwareTarget = Esp32HardwareTarget.values[idx];
        }
      }
      if (savedDisplayProfile != null && savedDisplayProfile.isNotEmpty) {
        _displayProfile = Esp32DisplayProfileExt.fromSlug(savedDisplayProfile);
      }

      if (savedName != null && savedName.trim().isNotEmpty) {
        _boatName = savedName.trim();
      }
      if (savedSsid != null && savedSsid.trim().isNotEmpty) {
        _softApSsid = savedSsid.trim();
      }
      if (savedPass != null && savedPass.trim().isNotEmpty) {
        _softApPass = savedPass.trim();
      }
      if (savedCounter != null) {
        _usbBoatCounter = (int.tryParse(savedCounter) ?? 1).clamp(1, 999);
      }
      if (savedHost != null && savedHost.trim().isNotEmpty) {
        final parsedPort = int.tryParse(savedPort ?? '') ?? ws.port;
        ws.configure(host: savedHost.trim(), port: parsedPort.clamp(1, 65535));
      } else if (savedPort != null) {
        final parsedPort = int.tryParse(savedPort);
        if (parsedPort != null && parsedPort >= 1 && parsedPort <= 65535) {
          ws.configure(host: ws.host, port: parsedPort);
        }
      }
      if (savedAesEnabled != null) {
        crypto.setEnabled(savedAesEnabled == 'true');
      } else {
        crypto.setEnabled(true);
      }
      if (savedPsk != null && savedPsk.trim().isNotEmpty) {
        crypto.setKey(savedPsk.trim());
      } else {
        // Automatic 32-byte key synced silently across launches
        crypto.setKey(BoatCryptoService.defaultKey);
      }
      if (savedSpeedLimit != null) {
        final v = double.tryParse(savedSpeedLimit);
        if (v != null) _speedLimit = v.clamp(0.40, 1.00);
      }
      if (savedTrim != null) {
        final v = double.tryParse(savedTrim);
        if (v != null) _trimBalance = v.clamp(-0.20, 0.20);
      }
      if (savedEco != null) {
        _ecoMode = savedEco == 'true';
      }
      if (savedHeadlights != null &&
          (savedHeadlights == 'AUTO' || savedHeadlights == 'ON' || savedHeadlights == 'OFF')) {
        _headlightMode = savedHeadlights;
        _telemetry = _telemetry.copyWith(headlights: savedHeadlights == 'ON');
      }
      if (savedHomeLat != null && savedHomeLng != null) {
        final lat = double.tryParse(savedHomeLat);
        final lng = double.tryParse(savedHomeLng);
        if (lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180) {
          _homeCoord = LatLng(lat, lng);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  void setHardwareTarget(Esp32HardwareTarget target) {
    if (_hardwareTarget == target) return;
    _hardwareTarget = target;
    DatabaseService.instance.saveSetting('esp32_hw_target', target.index.toString());
    notifyListeners();
  }

  void setDisplayProfile(Esp32DisplayProfile profile) {
    if (_displayProfile == profile) return;
    _displayProfile = profile;
    DatabaseService.instance.saveSetting('esp32_display_profile', profile.slug);
    if (hasLiveFeed) {
      _dispatchBoatCommand({'cmd': 'set_display_profile', 'display_profile': profile.slug});
    }
    notifyListeners();
  }

  void setOwnerProfile({
    String? name,
    String? mobile,
    String? whatsapp,
    String? instagram,
    String? email,
  }) {
    final db = DatabaseService.instance;
    if (name != null) {
      _ownerName = name.trim().isEmpty ? 'RivSweep Operator' : name.trim();
      db.saveSetting('owner_name', _ownerName);
    }
    if (mobile != null) {
      _ownerMobile = mobile.trim();
      db.saveSetting('owner_mobile', _ownerMobile);
    }
    if (whatsapp != null) {
      _ownerWhatsapp = whatsapp.trim();
      db.saveSetting('owner_whatsapp', _ownerWhatsapp);
    }
    if (instagram != null) {
      _ownerInstagram = instagram.trim();
      db.saveSetting('owner_instagram', _ownerInstagram);
    }
    if (email != null) {
      _ownerEmail = email.trim();
      db.saveSetting('owner_email', _ownerEmail);
    }
    notifyListeners();
  }

  void setBoatName(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return;
    _boatName = cleaned;
    DatabaseService.instance.saveSetting('boat_name', cleaned);
    _dispatchBoatCommand({'cmd': 'set_boat_name', 'boat_name': cleaned});
    notifyListeners();
  }

  void incrementUsbBoatCounter() {
    _usbBoatCounter = (_usbBoatCounter + 1).clamp(1, 999);
    _boatName = nextAutoBoatName;
    DatabaseService.instance.saveSetting('usb_boat_counter', _usbBoatCounter.toString());
    DatabaseService.instance.saveSetting('boat_name', _boatName);
    notifyListeners();
  }

  void saveNvsConfig({
    required String boatName,
    required String ssid,
    required String password,
    required String psk,
  }) {
    if (boatName.trim().isNotEmpty) {
      _boatName = boatName.trim();
      DatabaseService.instance.saveSetting('boat_name', _boatName);
    }
    if (ssid.trim().isNotEmpty) {
      _softApSsid = ssid.trim();
      DatabaseService.instance.saveSetting('softap_ssid', _softApSsid);
    }
    if (password.trim().isNotEmpty) {
      _softApPass = password.trim();
      DatabaseService.instance.saveSetting('softap_pass', _softApPass);
    }
    if (psk.trim().isNotEmpty) {
      crypto.setKey(psk.trim());
      DatabaseService.instance.saveSetting('aes_psk', crypto.presharedKey);
    }
    _dispatchBoatCommand({
      'cmd': 'provision_boat',
      'boat_name': _boatName,
      'ssid': _softApSsid,
      'pass': _softApPass,
      'psk': crypto.presharedKey,
      'owner_name': _ownerName,
      'owner_mobile': _ownerMobile,
      'owner_whatsapp': _ownerWhatsapp,
      'owner_instagram': _ownerInstagram,
      'owner_email': _ownerEmail,
    });
    notifyListeners();
  }

  void _dispatchBoatCommand(Map<String, dynamic> cmd) {
    if (_isDemoMode) return;
    if (isConnected) {
      ws.sendCommand(cmd);
    }
    if (isUsbConnected) {
      BoatSerialService.instance.sendCommand(cmd);
    }
  }

  void setSpeedLimit(double limit) {
    if (!areDriveControlsEnabled) return;
    _speedLimit = limit.clamp(0.40, 1.00);
    DatabaseService.instance.saveSetting('speed_limit', _speedLimit.toStringAsFixed(2));
    notifyListeners();
  }

  /// Generates a unique per-boat SoftAP passphrase at setup time (Part F2).
  String generatePerBoatPassphrase() {
    final generated = BoatCryptoService.generateSoftApPassword();
    _softApPass = generated;
    DatabaseService.instance.saveSetting('softap_pass', generated);
    notifyListeners();
    return generated;
  }

  /// Evaluates compass & heading fusion dynamically against current [mapBearingDeg] (Part D).
  HeadingSolution evaluateHeadingForBearing(double mapBearingDeg) {
    final now = _clock();
    final age = _lastTelemetryAt == null ? const Duration(hours: 1) : now.difference(_lastTelemetryAt!);
    final dtSec = _lastHeadingSampleAt == null
        ? 1.0
        : (now.difference(_lastHeadingSampleAt!).inMilliseconds / 1000.0).clamp(0.05, 10.0);
    final refPos = effectiveBoatMapPos;

    return CompassHeadingMath.evaluate(
      imuMagneticYawDeg: _telemetry.yaw,
      lat: refPos.latitude,
      lng: refPos.longitude,
      speedMps: _telemetry.speed,
      mapBearingDeg: mapBearingDeg,
      hasLiveTelemetry: hasLiveFeed,
      telemetryAge: age,
      gpsCourseDeg: _gpsCourseDeg,
      previousSmoothedHeadingDeg: _smoothedHeadingDeg ?? _telemetry.yaw,
      dtSeconds: dtSec,
      headingSensorAvailable: !hasLiveFeed ||
          _telemetry.imuOk ||
          (_telemetry.hasValidGpsCoord && _telemetry.speed > CompassHeadingMath.gpsBlendSpeedThresholdMps),
    );
  }

  /// Explicit ARM / DISARM motor gating with 60s idle auto-disarm (Part A2).
  void arm() {
    if (!hasLiveFeed) return;
    _isArmed = true;
    _lastArmedActivityAt = _clock();
    _deadmanWarning = null;
    DatabaseService.instance.logOperatorAction('ARM', 'Motors armed for $_boatName');
    _dispatchBoatCommand({'cmd': 'arm', 'armed': true});
    notifyListeners();
  }

  void disarm({String reason = 'Manual disarm'}) {
    final wasArmed = _isArmed;
    _isArmed = false;
    _joystickStreamActive = false;
    _leftMotorPwm = 0;
    _rightMotorPwm = 0;
    _dispatchBoatCommand({'cmd': 'manual', 'left': 0, 'right': 0});
    _dispatchBoatCommand({'cmd': 'arm', 'armed': false});
    if (wasArmed) {
      DatabaseService.instance.logOperatorAction('DISARM', reason);
    }
    notifyListeners();
  }

  void clearDeadmanWarning() {
    if (_deadmanWarning != null) {
      _deadmanWarning = null;
      notifyListeners();
    }
  }

  /// Runs every 150ms (and callable deterministically in tests) to enforce:
  /// - 2s telemetry freshness & LOST transition (Part A1, B1)
  /// - Link-loss & 60s idle auto-disarm (Part A2)
  /// - 500ms joystick dead-man cutoff & warning (Part A3)
  void runSafetyWatchdogTick() {
    final now = _clock();
    bool changed = false;

    if (_hasReceivedLiveTelemetry && _lastTelemetryAt != null) {
      final staleMs = now.difference(_lastTelemetryAt!).inMilliseconds;
      if (staleMs >= kTelemetryFreshMaxMs && _connectionStatus == ConnectionStatus.connected && !_isDemoMode) {
        _connectionStatus = ConnectionStatus.lost;
        _connectionError = 'Telemetry link stale (>2s). Waiting for signal.';
        changed = true;
      }
    }

    if (!hasLiveFeed && _isArmed) {
      disarm(reason: 'Telemetry stale / link lost');
      changed = true;
    }

    if (_isArmed && _lastArmedActivityAt != null) {
      if (now.difference(_lastArmedActivityAt!).inSeconds >= kArmIdleDisarmSeconds) {
        disarm(reason: 'Auto-disarmed after ${kArmIdleDisarmSeconds}s idle');
        changed = true;
      }
    }

    if (_joystickStreamActive && _lastJoystickUpdateAt != null) {
      if (now.difference(_lastJoystickUpdateAt!).inMilliseconds > kDeadmanTimeoutMs) {
        _joystickStreamActive = false;
        _leftMotorPwm = 0;
        _rightMotorPwm = 0;
        _deadmanWarning = 'Joystick stream paused (>${kDeadmanTimeoutMs}ms) — motors zeroed';
        _dispatchBoatCommand({'cmd': 'manual', 'left': 0, 'right': 0});
        changed = true;
      }
    }

    if (changed) notifyListeners();
  }

  Future<String?> refreshWifiSsid() async {
    _detectedWifiSsid = await WifiSsidService.instance.getCurrentSsid();
    notifyListeners();
    return _detectedWifiSsid;
  }

  void toggleDemoMode(bool enable) {
    _isDemoMode = enable;
    _connectionError = null;
    if (enable) {
      ws.disconnect();
      final devCoord = DeviceLocationService.instance.currentCoord;
      if (devCoord != null) {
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
      _connectionStatus = ConnectionStatus.connected;
      _hasReceivedLiveTelemetry = true;
      _lastTelemetryAt = _clock();
      demo.start();
      DatabaseService.instance.logOperatorAction('DEMO_ON', 'Demo telemetry started');
    } else {
      demo.stop();
      disarm(reason: 'Demo mode exited');
      _lastTelemetryAt = null;
      _hasReceivedLiveTelemetry = false;
      _connectionStatus = ws.status;
      DatabaseService.instance.logOperatorAction('DEMO_OFF', 'Demo telemetry stopped');
    }
    notifyListeners();
  }

  void toggleEncryption(bool enable) {
    crypto.setEnabled(enable);
    DatabaseService.instance.saveSetting('aes_enabled', enable.toString());
    notifyListeners();
  }

  void setPreSharedKey(String key) {
    final cleaned = key.trim();
    if (cleaned.isEmpty) return;
    crypto.setKey(cleaned);
    DatabaseService.instance.saveSetting('aes_psk', cleaned);
    notifyListeners();
  }

  void rotateAutomaticPreSharedKey() {
    final generated = BoatCryptoService.generateAutoKey();
    setPreSharedKey(generated);
  }

  void connectWebSocket([String? host, int? port]) async {
    if (host != null && port != null) {
      final cleanHost = host.trim().isNotEmpty ? host.trim() : ws.host;
      final safePort = port.clamp(1, 65535);
      ws.configure(host: cleanHost, port: safePort);
      DatabaseService.instance.saveSetting('ws_host', cleanHost);
      DatabaseService.instance.saveSetting('ws_port', safePort.toString());
    }
    if (_isDemoMode) return;

    await refreshWifiSsid();
    if (!canStartWifiConnect) {
      _connectionError = 'Not on Boat Wi-Fi ($_softApSsid). Join Boat Wi-Fi first, then Retry.';
      notifyListeners();
      return;
    }
    _connectionError = null;
    ws.connect();
  }

  void connect([String? host, int? port]) => connectWebSocket(host, port);

  void disconnectWebSocket() {
    if (!_isDemoMode) {
      disarm(reason: 'Operator disconnected');
      ws.disconnect();
      BoatSerialService.instance.close();
      _isUsbConnected = false;
      _hasLiveFirmwareRead = false;
      _isOneClickConnecting = false;
      _connectionError = null;
      notifyListeners();
    }
  }

  /// Smart 1-Click Connect Sequence gated by SSID detection (Part B1, B5):
  /// 1. Searching -> checks USB Serial & detects connected Wi-Fi SSID first.
  /// 2. Refuses Wi-Fi connect loop unless connected to Boat Wi-Fi (or USB present).
  /// 3. Bounded 6s connect timeout -> clean Retry message (never infinite spinner).
  Future<bool> connectOneClick() async {
    if (_isOneClickConnecting) return hasLiveFeed;
    if (_isDemoMode) toggleDemoMode(false);

    _isOneClickConnecting = true;
    _connectionError = null;
    _connectionStatus = ConnectionStatus.searching;
    _oneClickStatusText = 'Searching Wi-Fi SSID & USB...';
    ws.setSearching();
    notifyListeners();

    try {
      // Step 1: Check USB Serial (Windows wired)
      if (!kIsWeb &&
          Platform.isWindows &&
          !Platform.environment.containsKey('FLUTTER_TEST')) {
        await UsbFlashService.instance.scanNow();
        final activeCom = UsbFlashService.instance.activePort;
        if (activeCom != null) {
          final ok = await BoatSerialService.instance.open(activeCom.port, baud: 115200);
          if (ok) {
            _isUsbConnected = true;
            _connectionStatus = ConnectionStatus.connected;
            _dispatchBoatCommand({'cmd': 'set_boat_name', 'boat_name': _boatName});
            notifyListeners();
            return true;
          }
        }
      }

      // Step 2: Detect Boat Wi-Fi SSID BEFORE starting WebSocket loop (Part B5)
      await refreshWifiSsid();
      if (!isOnBoatWifi) {
        _connectionStatus = _hasReceivedLiveTelemetry ? ConnectionStatus.lost : ConnectionStatus.disconnected;
        _connectionError =
            'Join Boat Wi-Fi ("$_softApSsid") in settings first — current Wi-Fi: ${_detectedWifiSsid ?? "None"}.';
        return false;
      }

      // Step 3: Timed WebSocket Connect (6s max, then Retry error — never spins forever)
      _connectionStatus = ConnectionStatus.connecting;
      _oneClickStatusText = 'Connecting to RivSweep...';
      notifyListeners();

      ws.connect();
      for (int i = 0; i < 12; i++) {
        if (isConnected) {
          _connectionError = null;
          return true;
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }

      _connectionStatus = _hasReceivedLiveTelemetry ? ConnectionStatus.lost : ConnectionStatus.disconnected;
      _connectionError =
          ws.lastError ?? 'Timed out connecting to RivSweep at ${ws.host}:${ws.port}. Check Boat Wi-Fi and tap Retry.';
      return false;
    } finally {
      _isOneClickConnecting = false;
      _oneClickStatusText = '';
      notifyListeners();
    }
  }

  /// Windows-only explicit helper invoked from Step 1 when operator requests auto-join.
  Future<bool> joinBoatWifiWindows() async {
    await _joinBoatWifiSilentlyWindows();
    await refreshWifiSsid();
    return isOnBoatWifi;
  }

  /// Post-Flash USB Auto-Connect Sequence:
  /// Waits 2.2s for native USB boards (`ESP32-S3`/`C3`/`S2`/`C6`) to re-enumerate
  /// after `hard-reset`, opens Serial at `115200` baud, provisions Boat NVS identity
  /// (unless [preserveExistingNvs] is true), binds live USB session immediately,
  /// and triggers silent Windows Wi-Fi join.
  Future<bool> completeUsbPostFlashConnection({
    required String port,
    required String boatName,
    bool preserveExistingNvs = false,
  }) async {
    final cleanedName = boatName.trim().isNotEmpty ? boatName.trim() : _boatName;
    if (!preserveExistingNvs) {
      _boatName = cleanedName;
      DatabaseService.instance.saveSetting('boat_name', cleanedName);
    }

    await Future.delayed(const Duration(milliseconds: 2200));
    final refreshedPorts = await UsbFlashService.instance.scanNow();
    final targetPort = refreshedPorts.any((p) => p.port == port)
        ? port
        : (refreshedPorts.isNotEmpty ? refreshedPorts.first.port : port);

    final serialOk = await BoatSerialService.instance.open(targetPort, baud: 115200);
    if (serialOk) {
      _isUsbConnected = true;
      if (!preserveExistingNvs) {
        if (_softApPass.trim().isEmpty) {
          generatePerBoatPassphrase();
        }
        await BoatSerialService.instance.sendCommand({
          'cmd': 'provision_boat',
          'boat_name': cleanedName,
          'ssid': _softApSsid,
          'pass': _softApPass,
          'psk': crypto.presharedKey,
          'owner_name': _ownerName,
          'owner_mobile': _ownerMobile,
          'owner_whatsapp': _ownerWhatsapp,
          'owner_instagram': _ownerInstagram,
          'owner_email': _ownerEmail,
          'display_profile': _displayProfile.slug,
        });
      }
      DatabaseService.instance.logOperatorAction('USB_CONNECT', 'Post-flash USB link bound on $targetPort');
    }
    notifyListeners();

    // Also link Wi-Fi SoftAP in background without blocking return to Home Map
    unawaited(Future(() async {
      await _joinBoatWifiSilentlyWindows();
      connectWebSocket();
    }));

    return serialOk || isConnected;
  }

  String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  Future<void> _joinBoatWifiSilentlyWindows() async {
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    final candidateSsids = <String>[
      _softApSsid,
      'RivSweep_01',
      'RiverBoat_Network',
    ].where((s) => s.trim().isNotEmpty).toSet().toList();

    for (final ssid in candidateSsids) {
      final xmlFile = File(p.join(
        Directory.systemTemp.path,
        'rivsweep_wlan_${ssid.replaceAll(RegExp(r'[^\w]'), '_')}.xml',
      ));
      try {
        final escapedSsid = _escapeXml(ssid);
        final escapedPass = _escapeXml(_softApPass.isNotEmpty ? _softApPass : 'rivercleaner');
        final hexName = ssid.codeUnits.map((c) => c.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
        final xml = '''<?xml version="1.0"?>
<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">
  <name>$escapedSsid</name>
  <SSIDConfig>
    <SSID>
      <hex>$hexName</hex>
      <name>$escapedSsid</name>
    </SSID>
  </SSIDConfig>
  <connectionType>ESS</connectionType>
  <connectionMode>manual</connectionMode>
  <MSM>
    <security>
      <authEncryption>
        <authentication>WPA2PSK</authentication>
        <encryption>AES</encryption>
        <useOneX>false</useOneX>
      </authEncryption>
      <sharedKey>
        <keyType>passPhrase</keyType>
        <protected>false</protected>
        <keyMaterial>$escapedPass</keyMaterial>
      </sharedKey>
    </security>
  </MSM>
</WLANProfile>''';
        await xmlFile.writeAsString(xml, flush: true);
        await Process.run('netsh', ['wlan', 'add', 'profile', 'filename=${xmlFile.path}'])
            .timeout(const Duration(seconds: 3));
        final connRes = await Process.run('netsh', ['wlan', 'connect', 'name=$ssid', 'ssid=$ssid'])
            .timeout(const Duration(seconds: 3));
        if (connRes.exitCode == 0) {
          break;
        }
      } catch (e) {
        debugPrint('[BoatProvider] Silent netsh Wi-Fi join ($ssid): $e');
      } finally {
        try {
          if (xmlFile.existsSync()) xmlFile.deleteSync();
        } catch (_) {}
      }
    }
  }

  void _onNewTelemetry(TelemetryData data) {
    final now = _clock();
    final currCoord = LatLng(data.lat, data.lng);
    if (data.hasValidGpsCoord) {
      _lastValidBoatCoord = currCoord;
      if (_prevHeadingCoord != null &&
          _haversineMeters(_prevHeadingCoord!, currCoord) >= 0.35) {
        _gpsCourseDeg = _calculateBearing(_prevHeadingCoord!, currCoord);
      }
      _prevHeadingCoord = currCoord;
    }

    final refPos = _lastValidBoatCoord ?? DeviceLocationService.instance.currentCoord ?? _homeCoord;
    final dtSec = _lastHeadingSampleAt == null
        ? 1.0
        : (now.difference(_lastHeadingSampleAt!).inMilliseconds / 1000.0).clamp(0.05, 10.0);
    final headingOk = data.imuOk ||
        (data.hasValidGpsCoord && data.speed > CompassHeadingMath.gpsBlendSpeedThresholdMps);
    final headingEval = CompassHeadingMath.evaluate(
      imuMagneticYawDeg: data.yaw,
      lat: refPos.latitude,
      lng: refPos.longitude,
      speedMps: data.speed,
      mapBearingDeg: 0.0,
      hasLiveTelemetry: true,
      telemetryAge: Duration.zero,
      gpsCourseDeg: _gpsCourseDeg,
      previousSmoothedHeadingDeg: _smoothedHeadingDeg ?? data.yaw,
      dtSeconds: dtSec,
      headingSensorAvailable: headingOk,
    );
    if (headingOk) {
      _smoothedHeadingDeg = headingEval.trueHeadingDeg;
      _lastHeadingSampleAt = now;
    }

    _telemetry = data;
    _hasReceivedLiveTelemetry = true;
    _lastTelemetryAt = now;
    _connectionError = null;
    if (!_isDemoMode && data.fwVer.trim().isNotEmpty) {
      _hasLiveFirmwareRead = true;
    }
    if (!_isDemoMode && _connectionStatus != ConnectionStatus.connected && (isConnected || isUsbConnected)) {
      _connectionStatus = ConnectionStatus.connected;
    }

    if (!_isDemoMode && isConnected) {
      BoardDetectorService.instance.updateFromWifiTelemetry(data);
    }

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

  // Commands to ESP32 — Fail-safe gated (Parts A1, A2, A3, H3)
  void sendManualDrive(double x, double y) {
    // Hard safety gate: motors output strictly 0 unless CONNECTED + FRESH TELEMETRY + ARMED
    if (!areDriveControlsEnabled || !_isArmed) {
      if (_leftMotorPwm != 0 || _rightMotorPwm != 0) {
        _leftMotorPwm = 0;
        _rightMotorPwm = 0;
        _joystickStreamActive = false;
        _dispatchBoatCommand({'cmd': 'manual', 'left': 0, 'right': 0});
        notifyListeners();
      }
      return;
    }

    // Skid-steering differential drive mixing:
    final throttle = -y * 255.0 * _speedLimit;
    final turn = x * 255.0 * _speedLimit;

    int left = (throttle + turn).round().clamp(-255, 255);
    int right = (throttle - turn).round().clamp(-255, 255);

    if ((x == 0.0 && y == 0.0) || (throttle.abs() < 12 && turn.abs() < 12)) {
      left = 0;
      right = 0;
    }

    final isZeroStop = (left == 0 && right == 0);
    final now = _clock();
    _lastArmedActivityAt = now;

    if (isZeroStop) {
      _joystickStreamActive = false;
      _deadmanWarning = null;
    } else {
      _joystickStreamActive = true;
      _lastJoystickUpdateAt = now;
      _deadmanWarning = null;
    }

    // Never throttle (0, 0) release commands so PWM always clears cleanly
    if (!isZeroStop && now.difference(_lastDriveDispatch).inMilliseconds < 80) {
      return;
    }
    _lastDriveDispatch = now;

    _leftMotorPwm = left;
    _rightMotorPwm = right;

    if (_isDemoMode) {
      demo.setMode('MANUAL');
      notifyListeners();
      return;
    }

    _dispatchBoatCommand({
      'cmd': 'manual',
      'left': left,
      'right': right,
    });
    notifyListeners();
  }

  void cycleConveyor() {
    if (!areDriveControlsEnabled) return;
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
    if (!areDriveControlsEnabled) return;
    if (_telemetry.mode == 'ANCHOR') {
      DatabaseService.instance.logOperatorAction('RELEASE_ANCHOR', 'Anchor released (hold confirmed)');
      setMode('MANUAL');
    } else {
      DatabaseService.instance.logOperatorAction('ANCHOR', 'Anchor hold engaged');
      setMode('ANCHOR');
    }
  }

  void toggleStopStart({VoidCallback? onResumeMission, VoidCallback? onPauseMission}) {
    if (onPauseMission != null) {
      onPauseMission();
    }
    emergencyStop();
  }

  void toggleRth() {
    if (!areDriveControlsEnabled) return;
    if (_telemetry.mode == 'RTH') {
      DatabaseService.instance.logOperatorAction('CANCEL_RTH', 'Return-to-home cancelled');
      setMode('MANUAL');
    } else {
      returnToHome();
    }
  }

  void sendConveyor(int state) {
    if (!areDriveControlsEnabled) return;
    _telemetry = _telemetry.copyWith(conveyor: state);
    if (_isArmed) _lastArmedActivityAt = _clock();
    DatabaseService.instance.logOperatorAction('CONVEYOR', 'Conveyor state set to $state');
    if (_isDemoMode) {
      demo.setConveyor(state);
      notifyListeners();
      return;
    }
    _dispatchBoatCommand({'cmd': 'conveyor', 'state': state});
    notifyListeners();
  }

  void setMode(String mode) {
    if (!areDriveControlsEnabled && mode != 'STOP') return;
    _telemetry = _telemetry.copyWith(mode: mode);
    if (mode == 'STOP') {
      _telemetry = _telemetry.copyWith(speed: 0.0, conveyor: 0);
      _leftMotorPwm = 0;
      _rightMotorPwm = 0;
      _joystickStreamActive = false;
    }
    if (_isDemoMode) {
      demo.setMode(mode);
      notifyListeners();
      return;
    }
    _dispatchBoatCommand({'cmd': 'mode', 'value': mode});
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
    _joystickStreamActive = false;
    _deadmanWarning = null;
    _isArmed = false;
    DatabaseService.instance.logOperatorAction('E_STOP', 'E-STOP (all motors) triggered');
    if (_isDemoMode) {
      demo.setMode('STOP');
      demo.setConveyor(0);
    } else {
      _dispatchBoatCommand({'cmd': 'mode', 'value': 'STOP'});
      _dispatchBoatCommand({'cmd': 'conveyor', 'state': 0});
      _dispatchBoatCommand({'cmd': 'manual', 'left': 0, 'right': 0});
      _dispatchBoatCommand({'cmd': 'arm', 'armed': false});
    }
    notifyListeners();
  }

  void returnToHome() {
    if (!areDriveControlsEnabled) return;
    DatabaseService.instance.logOperatorAction('RTH', 'Return-to-home activated');
    setMode('RTH');
  }

  void setHome(LatLng coord) {
    _homeCoord = coord;
    DatabaseService.instance.saveSetting('home_lat', coord.latitude.toStringAsFixed(6));
    DatabaseService.instance.saveSetting('home_lng', coord.longitude.toStringAsFixed(6));
    DatabaseService.instance.logOperatorAction(
      'SET_HOME',
      'Home set to ${coord.latitude.toStringAsFixed(5)}, ${coord.longitude.toStringAsFixed(5)}',
    );
    if (!_isDemoMode) {
      _dispatchBoatCommand({'cmd': 'set_home', 'lat': coord.latitude, 'lng': coord.longitude});
    }
    notifyListeners();
  }

  void setHomeAtDevice() {
    if (!areDriveControlsEnabled) return;
    final dev = DeviceLocationService.instance.currentCoord;
    if (dev != null) {
      setHome(dev);
    }
  }

  void setSafetyLimits({required bool enabled, double maxDistM = 100.0}) {
    if (!_isDemoMode) {
      _dispatchBoatCommand({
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
      _dispatchBoatCommand({
        'cmd': 'sync_rth_route',
        'seq': seq,
        'pts': formattedPts,
      });
    }
  }

  void gotoWaypoint(LatLng coord) {
    if (!areDriveControlsEnabled) return;
    if (_isDemoMode) {
      demo.setMode('GOTO');
      demo.moveToward(coord.latitude, coord.longitude);
      return;
    }
    _dispatchBoatCommand({'cmd': 'goto', 'lat': coord.latitude, 'lng': coord.longitude});
  }

  void setTrimBalance(double balance) {
    if (!areDriveControlsEnabled) return;
    _trimBalance = balance.clamp(-0.20, 0.20);
    DatabaseService.instance.saveSetting('trim_balance', _trimBalance.toStringAsFixed(3));
    final left = trimLeftMultiplier;
    final right = trimRightMultiplier;

    if (!_isDemoMode) {
      _dispatchBoatCommand({
        'cmd': 'set_trim',
        'left': double.parse(left.toStringAsFixed(2)),
        'right': double.parse(right.toStringAsFixed(2)),
      });
    }
    notifyListeners();
  }

  void resetTrim() {
    if (!areDriveControlsEnabled) return;
    setTrimBalance(0.0);
  }

  void setHeadlights(String mode) {
    if (!areDriveControlsEnabled) return;
    _headlightMode = mode;
    DatabaseService.instance.saveSetting('headlight_mode', mode);
    _telemetry = _telemetry.copyWith(headlights: mode == 'ON');
    if (_isDemoMode) {
      demo.setHeadlights(mode == 'ON');
    } else {
      _dispatchBoatCommand({'cmd': 'headlights', 'mode': mode});
    }
    notifyListeners();
  }

  void cycleHeadlightMode() {
    if (!areDriveControlsEnabled) return;
    if (_headlightMode == 'AUTO') {
      setHeadlights('ON');
    } else if (_headlightMode == 'ON') {
      setHeadlights('OFF');
    } else {
      setHeadlights('AUTO');
    }
  }

  void toggleEcoMode() {
    if (!areDriveControlsEnabled) return;
    _ecoMode = !_ecoMode;
    DatabaseService.instance.saveSetting('eco_mode', _ecoMode.toString());
    if (_isDemoMode) {
      demo.setEco(_ecoMode);
    } else {
      _dispatchBoatCommand({'cmd': 'eco', 'enabled': _ecoMode});
    }
    notifyListeners();
  }

  @visibleForTesting
  void setClockForTest(DateTime Function() clock) {
    _clock = clock;
  }

  @visibleForTesting
  void setConnectionStateForTest({
    required ConnectionStatus status,
    TelemetryData? telemetry,
    DateTime? lastTelemetryAt,
    bool? hasLiveFirmwareRead,
  }) {
    _connectionStatus = status;
    if (telemetry != null) {
      _telemetry = telemetry;
    }
    if (lastTelemetryAt != null) {
      _hasReceivedLiveTelemetry = true;
      _lastTelemetryAt = lastTelemetryAt;
    } else if (status == ConnectionStatus.disconnected) {
      _hasReceivedLiveTelemetry = false;
      _lastTelemetryAt = null;
    }
    if (hasLiveFirmwareRead != null) {
      _hasLiveFirmwareRead = hasLiveFirmwareRead;
    } else if (status == ConnectionStatus.disconnected || status == ConnectionStatus.lost) {
      _hasLiveFirmwareRead = false;
    }
    if (!hasLiveFeed && _isArmed) {
      _isArmed = false;
      _leftMotorPwm = 0;
      _rightMotorPwm = 0;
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
    _safetyWatchdogTimer?.cancel();
    _loiterTimer?.cancel();
    if (_usbPortListener != null) {
      UsbFlashService.instance.activePortNotifier.removeListener(_usbPortListener!);
      BoardDetectorService.instance.detectedBoardNotifier.removeListener(_usbPortListener!);
    }
    _wsTelemetrySub?.cancel();
    _wsStatusSub?.cancel();
    _demoTelemetrySub?.cancel();
    _serialTelemetrySub?.cancel();
    _serialConnSub?.cancel();
    ws.dispose();
    demo.dispose();
    super.dispose();
  }
}
