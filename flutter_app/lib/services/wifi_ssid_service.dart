import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Offline Wi-Fi SSID reader to verify the tablet/laptop is actually on the
/// boat SoftAP network before starting a Wi-Fi connect loop (Part B5).
class WifiSsidService {
  WifiSsidService._();
  static final WifiSsidService instance = WifiSsidService._();

  static const MethodChannel _channel = MethodChannel('com.falix.rivsweep/wifi');

  /// Optional test hook to override detected SSID deterministically in widget/unit tests.
  Future<String?> Function()? debugSsidProvider;

  Future<String?> getCurrentSsid() async {
    if (debugSsidProvider != null) {
      return await debugSsidProvider!();
    }
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }

    try {
      if (Platform.isAndroid) {
        final res = await _channel
            .invokeMethod<String>('getConnectedWifiSsid')
            .timeout(const Duration(seconds: 2));
        return _cleanSsid(res);
      }

      if (Platform.isWindows) {
        final res = await Process.run('netsh', ['wlan', 'show', 'interfaces'])
            .timeout(const Duration(seconds: 2));
        if (res.exitCode == 0) {
          final lines = res.stdout.toString().split(RegExp(r'\r?\n'));
          for (final line in lines) {
            final m = RegExp(r'^\s*SSID\s*:\s*(.+)$', caseSensitive: false)
                .firstMatch(line);
            if (m != null) {
              return _cleanSsid(m.group(1));
            }
          }
        }
      }

      if (Platform.isLinux) {
        final res = await Process.run(
          'nmcli',
          ['-t', '-f', 'active,ssid', 'dev', 'wifi'],
        ).timeout(const Duration(seconds: 2));
        if (res.exitCode == 0) {
          for (final line in res.stdout.toString().split('\n')) {
            if (line.startsWith('yes:')) {
              return _cleanSsid(line.substring(4));
            }
          }
        }
      }
    } catch (_) {}

    return null;
  }

  static String? _cleanSsid(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.startsWith('"') && s.endsWith('"') && s.length >= 2) {
      s = s.substring(1, s.length - 1).trim();
    }
    if (s.isEmpty ||
        s == '<unknown ssid>' ||
        s.toLowerCase() == 'bssid' ||
        s.toLowerCase() == 'none') {
      return null;
    }
    return s;
  }

  static bool matchesBoatWifi(String? currentSsid, String configuredSsid) {
    if (currentSsid == null || currentSsid.trim().isEmpty) return false;
    final norm = currentSsid.trim().toLowerCase();
    final target = configuredSsid.trim().toLowerCase();
    if (norm == target && target.isNotEmpty) return true;
    return norm.startsWith('rivsweep') || norm.startsWith('riverboat');
  }
}
