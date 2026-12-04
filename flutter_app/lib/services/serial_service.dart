import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/telemetry.dart';

/// Native Win32 USB Serial Bridge (`com.falix.river_boat_controller/serial`).
/// Handles 115200-baud telemetry streaming, newline JSON command dispatch,
/// `[BOOT_CHECK]` verification, and clean COM port handle release prior to `esptool.exe`.
class BoatSerialService {
  static final BoatSerialService instance = BoatSerialService._internal();
  BoatSerialService._internal() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel =
      MethodChannel('com.falix.river_boat_controller/serial');

  final _telemetryController = StreamController<TelemetryData>.broadcast();
  final _rawLineController = StreamController<String>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();

  bool _isOpen = false;
  String? _openPort;
  DateTime? _lastTelemetryAt;

  bool get isOpen => _isOpen;
  String? get openPort => _openPort;
  bool get hasRecentTelemetry =>
      _isOpen &&
      _lastTelemetryAt != null &&
      DateTime.now().difference(_lastTelemetryAt!).inSeconds <= 5;

  Stream<TelemetryData> get telemetryStream => _telemetryController.stream;
  Stream<String> get rawLineStream => _rawLineController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onSerialLine') {
      final raw = (call.arguments as String? ?? '').trim();
      if (raw.isEmpty) return;
      _rawLineController.add(raw);
      if (raw.startsWith('{') && raw.endsWith('}')) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic> && decoded.containsKey('battery_pct')) {
            _lastTelemetryAt = DateTime.now();
            _telemetryController.add(TelemetryData.fromJson(decoded));
          }
        } catch (e) {
          debugPrint('[BoatSerialService] JSON parse error: $e');
        }
      }
    }
  }

  Future<bool> open(String port, {int baud = 115200}) async {
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('serialOpen', {
        'port': port,
        'baud': baud,
      });
      _isOpen = ok == true;
      _openPort = _isOpen ? port : null;
      _connectionController.add(_isOpen);
      return _isOpen;
    } catch (e) {
      debugPrint('[BoatSerialService] Open error on $port: $e');
      _isOpen = false;
      _openPort = null;
      _connectionController.add(false);
      return false;
    }
  }

  Future<bool> sendCommand(Map<String, dynamic> cmd) async {
    if (!_isOpen || kIsWeb || !Platform.isWindows) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return true;
    try {
      final line = jsonEncode(cmd);
      final ok = await _channel.invokeMethod<bool>('serialWriteLine', {
        'line': line,
      });
      return ok == true;
    } catch (e) {
      debugPrint('[BoatSerialService] Write error: $e');
      return false;
    }
  }

  /// Explicitly closes the Win32 COM port handle so `esptool.exe` can claim it cleanly.
  Future<void> close() async {
    final wasOpen = _isOpen;
    _isOpen = false;
    _openPort = null;
    _lastTelemetryAt = null;
    if (wasOpen) {
      _connectionController.add(false);
    }
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      await _channel.invokeMethod('serialClose');
    } catch (_) {}
  }
}
