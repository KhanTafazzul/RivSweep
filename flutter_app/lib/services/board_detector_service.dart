import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

import '../models/telemetry.dart';
import 'serial_service.dart';
import 'usb_flash_service.dart';

/// Immutable hardware profile of an auto-detected ESP32 board (USB or Wi-Fi).
class DetectedEspBoard {
  final String? comPort;
  final String friendlyName;
  final String pnpDeviceId;
  final String chipFamilyRaw;
  final String chipVariantSlug; // esp32 | esp32s3 | esp32c3 | esp32s2 | esp32c6
  final String displayModelLabel; // ESP32 | ESP32-S3 | ESP32-C3 | ESP32-S2 | ESP32-C6
  final String revision;
  final int flashSizeMb;
  final String? macAddress;
  final bool isWifiDetected;
  final bool isProbedFromEsptool;

  const DetectedEspBoard({
    this.comPort,
    this.friendlyName = '',
    this.pnpDeviceId = '',
    required this.chipFamilyRaw,
    required this.chipVariantSlug,
    required this.displayModelLabel,
    this.revision = 'v1.0',
    this.flashSizeMb = 4,
    this.macAddress,
    this.isWifiDetected = false,
    this.isProbedFromEsptool = false,
  });

  /// Full UI hardware profile string: e.g. `ESP32-S3 (Rev v0.2 • 8MB Flash) • COM5`
  String get fullProfileLabel {
    final revPart = revision.isNotEmpty ? 'Rev $revision' : 'Rev 1.0';
    final base = '$displayModelLabel ($revPart • ${flashSizeMb}MB Flash)';
    if (comPort != null && comPort!.isNotEmpty) {
      return '$base • $comPort';
    }
    return isWifiDetected ? '$base • WI-FI OTA' : base;
  }

  /// Compact badge string: e.g. `ESP32-S3 • 8MB • COM5`
  String get compactBadgeLabel {
    final portSuffix = (comPort != null && comPort!.isNotEmpty) ? ' • $comPort' : '';
    return '$displayModelLabel • ${flashSizeMb}MB$portSuffix';
  }

  String get cacheKey =>
      '${comPort ?? "wifi"}|${macAddress ?? (pnpDeviceId.isNotEmpty ? pnpDeviceId : chipVariantSlug)}';
}

/// Automatically scans USB COM ports (`Win32_PnPEntity` + Espressif `VID_303A` & bridges)
/// every 2 seconds, probes exact chip variant/rev/flash/MAC via `esptool flash-id`,
/// caches per `(COM port + MAC)`, and falls back to live Wi-Fi telemetry detection.
class BoardDetectorService extends ChangeNotifier {
  static final BoardDetectorService instance = BoardDetectorService._internal();
  BoardDetectorService._internal();

  final ValueNotifier<DetectedEspBoard?> detectedBoardNotifier = ValueNotifier(null);
  final ValueNotifier<DetectedEspBoard?> wifiBoardNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isProbingNotifier = ValueNotifier(false);
  final ValueNotifier<String?> probeErrorNotifier = ValueNotifier(null);
  final ValueNotifier<String?> manualChipSlugNotifier = ValueNotifier(null);

  static const List<({String? slug, String label, String badge})> chipSelectorOptions = [
    (slug: null, label: 'Auto-Detect', badge: 'AUTO'),
    (slug: 'esp32s3', label: 'ESP32-S3', badge: 'esp32s3'),
    (slug: 'esp32', label: 'ESP32 (Classic)', badge: 'esp32'),
    (slug: 'esp32c3', label: 'ESP32-C3', badge: 'esp32c3'),
    (slug: 'esp32s2', label: 'ESP32-S2', badge: 'esp32s2'),
    (slug: 'esp32c6', label: 'ESP32-C6', badge: 'esp32c6'),
  ];

  final Map<String, DetectedEspBoard> _cacheByPortAndMac = {};
  VoidCallback? _portListener;
  String? _lastPortKey;
  bool _started = false;
  bool _probingLock = false;
  int _hotPlugEventSeq = 0;

  DetectedEspBoard? get usbBoard => detectedBoardNotifier.value;
  DetectedEspBoard? get wifiBoard => wifiBoardNotifier.value;
  DetectedEspBoard? get activeBoard => usbBoard ?? wifiBoard;
  bool get isProbing => isProbingNotifier.value;
  String? get probeError => probeErrorNotifier.value;
  String? get manualChipSlug => manualChipSlugNotifier.value;
  bool get isManualChipOverride => manualChipSlugNotifier.value != null;
  bool get isAutoDetectFailed =>
      probeErrorNotifier.value != null && !(usbBoard?.isProbedFromEsptool ?? false);
  int get hotPlugEventSeq => _hotPlugEventSeq;

  String get effectiveChipSlug =>
      manualChipSlugNotifier.value ?? activeBoard?.chipVariantSlug ?? 'esp32';

  String get effectiveChipLabel {
    final override = manualChipSlugNotifier.value;
    if (override != null) {
      return normalizeChipVariant(override).$2;
    }
    return activeBoard?.displayModelLabel ?? 'ESP32';
  }

  String get chipSelectorSummary {
    final override = manualChipSlugNotifier.value;
    if (override != null) {
      return '${normalizeChipVariant(override).$2} (Manual)';
    }
    if (isProbing) return 'Detecting Chip...';
    if (isAutoDetectFailed) return 'Auto-Detect Failed — Select Chip';
    if (activeBoard != null) {
      return '${activeBoard!.displayModelLabel} (Auto-Detected)';
    }
    return 'Auto-Detect';
  }

  void setManualChipOverride(String? slug) {
    final normalized = (slug == null || slug.trim().isEmpty || slug.trim().toLowerCase() == 'auto')
        ? null
        : normalizeChipVariant(slug).$1;
    if (manualChipSlugNotifier.value != normalized) {
      manualChipSlugNotifier.value = normalized;
      notifyListeners();
    }
  }

  /// Normalizes any chip model string (`ESP32-S3 (QFN56)`, `ESP32-D0WD-V3`, `esp32c3`, etc.)
  /// into `(slug, displayLabel)`.
  static (String, String) normalizeChipVariant(String raw) {
    final upper = raw.toUpperCase();
    if (upper.contains('ESP32-S3') || upper.contains('ESP32S3')) {
      return ('esp32s3', 'ESP32-S3');
    }
    if (upper.contains('ESP32-C3') || upper.contains('ESP32C3')) {
      return ('esp32c3', 'ESP32-C3');
    }
    if (upper.contains('ESP32-S2') || upper.contains('ESP32S2')) {
      return ('esp32s2', 'ESP32-S2');
    }
    if (upper.contains('ESP32-C6') || upper.contains('ESP32C6')) {
      return ('esp32c6', 'ESP32-C6');
    }
    return ('esp32', 'ESP32');
  }

  /// Parses `esptool.exe --chip auto --port COMx --baud 115200 flash-id` stdout
  /// into a normalized [DetectedEspBoard].
  static DetectedEspBoard? parseEsptoolFlashIdOutput(
    String output, {
    required String port,
    String friendlyName = '',
    String pnpDeviceId = '',
  }) {
    if (output.trim().isEmpty) return null;

    // 1. Chip Family & Variant (prefers `Chip is ...`, falls back to `Detecting chip type...`)
    String chipRaw = '';
    final chipIsMatch = RegExp(
      r'Chip is\s+([^\r\n]+)',
      caseSensitive: false,
    ).firstMatch(output);
    if (chipIsMatch != null) {
      chipRaw = chipIsMatch.group(1)!.trim();
    } else {
      final detectMatch = RegExp(
        r'Detecting chip type\.{0,3}\s*([A-Z0-9\-]+)',
        caseSensitive: false,
      ).firstMatch(output);
      if (detectMatch != null) {
        chipRaw = detectMatch.group(1)!.trim();
      }
    }
    if (chipRaw.isEmpty) return null;

    final (slug, displayLabel) = normalizeChipVariant(chipRaw);

    // 2. Silicon revision (`(revision v0.2)` or `(revision v3.1)` or `revision 1`)
    String rev = 'v1.0';
    final revMatch = RegExp(
      r'revision\s+(v?[0-9]+(?:\.[0-9]+)?)',
      caseSensitive: false,
    ).firstMatch(output);
    if (revMatch != null) {
      final rawRev = revMatch.group(1)!.trim();
      rev = rawRev.toLowerCase().startsWith('v') ? rawRev : 'v$rawRev';
    }

    // 3. Detected flash size (`Detected flash size: 8MB`)
    int flashMb = 4;
    final flashMatch = RegExp(
      r'Detected flash size:\s*(\d+)\s*MB',
      caseSensitive: false,
    ).firstMatch(output);
    if (flashMatch != null) {
      flashMb = int.tryParse(flashMatch.group(1)!) ?? 4;
    }

    // 4. Physical MAC address (`MAC: xx:xx:xx:xx:xx:xx`)
    String? mac;
    final macMatch = RegExp(
      r'MAC:\s*([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})',
      caseSensitive: false,
    ).firstMatch(output);
    if (macMatch != null) {
      mac = macMatch.group(1)!.toLowerCase();
    }

    return DetectedEspBoard(
      comPort: port,
      friendlyName: friendlyName,
      pnpDeviceId: pnpDeviceId,
      chipFamilyRaw: chipRaw,
      chipVariantSlug: slug,
      displayModelLabel: displayLabel,
      revision: rev,
      flashSizeMb: flashMb,
      macAddress: mac,
      isWifiDetected: false,
      isProbedFromEsptool: true,
    );
  }

  /// Derives a fast provisional variant guess from USB VID/PID while `esptool flash-id` runs.
  static DetectedEspBoard provisionalFromPort(UsbComPort portInfo) {
    final pnp = portInfo.pnpDeviceId.toUpperCase();
    String slug = 'esp32';
    String label = 'ESP32';
    if (pnp.contains('VID_303A')) {
      if (pnp.contains('PID_0002')) {
        slug = 'esp32s2';
        label = 'ESP32-S2';
      } else if (pnp.contains('PID_1002')) {
        slug = 'esp32s3';
        label = 'ESP32-S3';
      } else if (pnp.contains('PID_1001')) {
        // Native USB-JTAG/Serial used across S3/C3/C6 — confirmed accurately by flash-id
        slug = 'esp32s3';
        label = 'ESP32 USB';
      }
    }
    return DetectedEspBoard(
      comPort: portInfo.port,
      friendlyName: portInfo.friendlyName,
      pnpDeviceId: portInfo.pnpDeviceId,
      chipFamilyRaw: portInfo.friendlyName,
      chipVariantSlug: slug,
      displayModelLabel: label,
      revision: 'v1.0',
      flashSizeMb: 4,
      isProbedFromEsptool: false,
    );
  }

  void startWatching() {
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    if (_started) {
      unawaited(UsbFlashService.instance.scanNow());
      return;
    }
    _started = true;

    _portListener = () {
      _handleActivePortChanged(UsbFlashService.instance.activePort);
    };
    UsbFlashService.instance.activePortNotifier.addListener(_portListener!);
    UsbFlashService.instance.startWatching();
    _handleActivePortChanged(UsbFlashService.instance.activePort);
  }

  void stopWatching() {
    if (_portListener != null) {
      UsbFlashService.instance.activePortNotifier.removeListener(_portListener!);
      _portListener = null;
    }
    _started = false;
  }

  void _handleActivePortChanged(UsbComPort? portInfo) {
    if (portInfo == null) {
      if (_lastPortKey != null || detectedBoardNotifier.value != null) {
        _lastPortKey = null;
        detectedBoardNotifier.value = null;
        isProbingNotifier.value = false;
        probeErrorNotifier.value = null;
        notifyListeners();
      }
      return;
    }

    final signature = '${portInfo.port}|${portInfo.pnpDeviceId}';
    if (_lastPortKey == signature && detectedBoardNotifier.value?.comPort == portInfo.port) {
      return;
    }
    _lastPortKey = signature;
    _hotPlugEventSeq++;
    unawaited(probeBoardVariant(portInfo.port, portInfo: portInfo));
  }

  /// Runs `esptool.exe --chip auto --port <COMx> --baud 115200 flash-id` (closing any
  /// open Dart serial handle first and waiting 250ms) and caches the parsed board by `(COM + MAC)`.
  Future<DetectedEspBoard?> probeBoardVariant(
    String comPort, {
    UsbComPort? portInfo,
    bool forceRefresh = false,
  }) async {
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return detectedBoardNotifier.value;
    }
    if (_probingLock || UsbFlashService.instance.isFlashing) {
      return detectedBoardNotifier.value;
    }

    // Fast path from per-(port+MAC) cache if PnP device ID already matches a cached board
    final activeUsb = portInfo ?? UsbFlashService.instance.activePort;
    if (!forceRefresh && activeUsb != null && activeUsb.port == comPort) {
      final cachedMatches = _cacheByPortAndMac.values.where(
        (b) =>
            b.comPort == comPort &&
            (activeUsb.pnpDeviceId.isEmpty || b.pnpDeviceId == activeUsb.pnpDeviceId),
      );
      if (cachedMatches.isNotEmpty) {
        final hit = cachedMatches.first;
        detectedBoardNotifier.value = hit;
        probeErrorNotifier.value = null;
        notifyListeners();
        return hit;
      }
    }

    _probingLock = true;
    isProbingNotifier.value = true;
    probeErrorNotifier.value = null;
    notifyListeners();

    try {
      final esptoolPath = await UsbFlashService.instance.findEsptoolPath();
      if (esptoolPath == null) {
        final fallback = activeUsb != null
            ? provisionalFromPort(activeUsb)
            : DetectedEspBoard(
                comPort: comPort,
                chipFamilyRaw: 'ESP32',
                chipVariantSlug: 'esp32',
                displayModelLabel: 'ESP32',
              );
        detectedBoardNotifier.value = fallback;
        probeErrorNotifier.value = 'Bundled esptool.exe not found; using default ESP32 profile.';
        return fallback;
      }

      // Close any active Dart Serial handle first and wait 250ms for COM release
      if (BoatSerialService.instance.isOpen) {
        await BoatSerialService.instance.close();
        await Future.delayed(const Duration(milliseconds: 250));
      }

      final res = await Process.run(
        esptoolPath,
        [
          '--chip',
          'auto',
          '--port',
          comPort,
          '--baud',
          '115200',
          'flash-id',
        ],
        runInShell: false,
      ).timeout(const Duration(seconds: 12));

      final combined = '${res.stdout}\n${res.stderr}';
      final parsed = parseEsptoolFlashIdOutput(
        combined,
        port: comPort,
        friendlyName: activeUsb?.friendlyName ?? '',
        pnpDeviceId: activeUsb?.pnpDeviceId ?? '',
      );

      if (parsed != null) {
        _cacheByPortAndMac[parsed.cacheKey] = parsed;
        detectedBoardNotifier.value = parsed;
        probeErrorNotifier.value = null;
        return parsed;
      }

      final fallback = activeUsb != null
          ? provisionalFromPort(activeUsb)
          : DetectedEspBoard(
              comPort: comPort,
              chipFamilyRaw: 'ESP32',
              chipVariantSlug: 'esp32',
              displayModelLabel: 'ESP32',
            );
      detectedBoardNotifier.value = fallback;
      probeErrorNotifier.value = 'Could not read flash-id on $comPort (baud sync skipped).';
      return fallback;
    } catch (e) {
      debugPrint('[BoardDetectorService] Probe error on $comPort: $e');
      final fallback = activeUsb != null
          ? provisionalFromPort(activeUsb)
          : DetectedEspBoard(
              comPort: comPort,
              chipFamilyRaw: 'ESP32',
              chipVariantSlug: 'esp32',
              displayModelLabel: 'ESP32',
            );
      detectedBoardNotifier.value = fallback;
      probeErrorNotifier.value = 'Probe failed on $comPort: $e';
      return fallback;
    } finally {
      _probingLock = false;
      isProbingNotifier.value = false;
      notifyListeners();
    }
  }

  /// Clears cached board records for a COM port when disconnected or swapped.
  void invalidatePortCache(String port) {
    _cacheByPortAndMac.removeWhere((_, b) => b.comPort == port);
    if (detectedBoardNotifier.value?.comPort == port) {
      detectedBoardNotifier.value = null;
      notifyListeners();
    }
  }

  /// Updates wireless variant detection directly from live 1Hz telemetry / `/version`.
  void updateFromWifiTelemetry(TelemetryData data) {
    final (slug, label) = normalizeChipVariant(
      data.chip.isNotEmpty ? data.chip : data.variant,
    );
    final revStr = 'v${data.chipRev}.0';
    final nextWifi = DetectedEspBoard(
      comPort: null,
      friendlyName: data.variant,
      chipFamilyRaw: data.variant,
      chipVariantSlug: slug,
      displayModelLabel: label,
      revision: revStr,
      flashSizeMb: data.flashMb > 0 ? data.flashMb : 4,
      isWifiDetected: true,
      isProbedFromEsptool: false,
    );

    final prev = wifiBoardNotifier.value;
    if (prev == null ||
        prev.chipVariantSlug != nextWifi.chipVariantSlug ||
        prev.flashSizeMb != nextWifi.flashSizeMb ||
        prev.revision != nextWifi.revision) {
      wifiBoardNotifier.value = nextWifi;
      notifyListeners();
    }
  }

  /// Probes `/version` over HTTP directly from ESP32 SoftAP when connected wirelessly.
  Future<DetectedEspBoard?> probeWifiVersion({String host = '192.168.4.1'}) async {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return wifiBoardNotifier.value;
    }
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      final req = await client.getUrl(Uri.parse('http://$host/version'));
      final resp = await req.close().timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final rawChip = decoded['chip'] as String? ?? decoded['variant'] as String? ?? 'esp32';
          final (slug, label) = normalizeChipVariant(rawChip);
          final revNum = (decoded['rev'] as num?)?.toInt() ?? 1;
          final flashMb = (decoded['flash_mb'] as num?)?.toInt() ?? 4;
          final board = DetectedEspBoard(
            comPort: null,
            friendlyName: decoded['variant'] as String? ?? label,
            chipFamilyRaw: decoded['variant'] as String? ?? label,
            chipVariantSlug: slug,
            displayModelLabel: label,
            revision: 'v$revNum',
            flashSizeMb: flashMb,
            isWifiDetected: true,
          );
          wifiBoardNotifier.value = board;
          notifyListeners();
          return board;
        }
      }
      client.close();
    } catch (e) {
      debugPrint('[BoardDetectorService] Wi-Fi /version probe error: $e');
    }
    return wifiBoardNotifier.value;
  }

  @visibleForTesting
  void injectDetectedBoardForTest(
    DetectedEspBoard? board, {
    bool probing = false,
    String? probeError,
  }) {
    isProbingNotifier.value = probing;
    probeErrorNotifier.value = probeError;
    detectedBoardNotifier.value = board;
    if (board != null) {
      _hotPlugEventSeq++;
    }
    notifyListeners();
  }

  @visibleForTesting
  void clearForTest() {
    _cacheByPortAndMac.clear();
    _lastPortKey = null;
    isProbingNotifier.value = false;
    probeErrorNotifier.value = null;
    manualChipSlugNotifier.value = null;
    detectedBoardNotifier.value = null;
    wifiBoardNotifier.value = null;
    _hotPlugEventSeq = 0;
    notifyListeners();
  }
}
