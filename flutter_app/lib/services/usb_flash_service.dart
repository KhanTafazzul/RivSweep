import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'github_release_service.dart';
import 'serial_service.dart';

class UsbComPort {
  final String port;
  final String friendlyName;
  final bool isEspBridge;

  const UsbComPort({
    required this.port,
    required this.friendlyName,
    this.isEspBridge = true,
  });

  @override
  String toString() => friendlyName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UsbComPort &&
          runtimeType == other.runtimeType &&
          port == other.port;

  @override
  int get hashCode => port.hashCode;
}

class UsbFlashResult {
  final bool success;
  final String? errorBanner;
  final List<String> logs;

  const UsbFlashResult({
    required this.success,
    this.errorBanner,
    this.logs = const [],
  });
}

class UsbFlashService {
  static final UsbFlashService instance = UsbFlashService._internal();
  UsbFlashService._internal();

  static final RegExp _espChipRegex = RegExp(
    r'CP210|CH340|CH910|FTDI|USB Serial|Silicon Labs|USB-SERIAL|UART',
    caseSensitive: false,
  );

  // Live 2-Second UsbPortWatcher State
  final ValueNotifier<List<UsbComPort>> detectedPortsNotifier = ValueNotifier([]);
  final ValueNotifier<UsbComPort?> activePortNotifier = ValueNotifier(null);
  Timer? _watcherTimer;
  bool _isScanning = false;
  bool _isFlashingNow = false;

  List<UsbComPort> get detectedPorts => detectedPortsNotifier.value;
  UsbComPort? get activePort => activePortNotifier.value;
  bool get isUsbEsp32Connected => activePortNotifier.value != null;

  void startWatching() {
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    if (_watcherTimer != null) return;
    scanNow();
    _watcherTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_isFlashingNow) {
        scanNow();
      }
    });
  }

  void stopWatching() {
    _watcherTimer?.cancel();
    _watcherTimer = null;
  }

  Future<List<UsbComPort>> scanNow() async {
    if (_isScanning) return detectedPortsNotifier.value;
    _isScanning = true;
    try {
      final discovered = await discoverComPorts();
      detectedPortsNotifier.value = discovered;

      final current = activePortNotifier.value;
      if (discovered.isEmpty) {
        if (current != null) {
          activePortNotifier.value = null;
        }
      } else if (current == null || !discovered.any((p) => p.port == current.port)) {
        // Automatically select newly plugged ESP32 COM port
        activePortNotifier.value = discovered.first;
      }
      return discovered;
    } finally {
      _isScanning = false;
    }
  }

  void selectPort(UsbComPort? port) {
    activePortNotifier.value = port;
  }

  /// Queries Windows Plug-and-Play COM ports matching known ESP32 USB-UART bridges.
  Future<List<UsbComPort>> discoverComPorts() async {
    if (kIsWeb || !Platform.isWindows) {
      return [];
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }

    final ports = <UsbComPort>[];
    final seenPorts = <String>{};

    try {
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r"Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\(COM\d+\)' } | Select-Object -ExpandProperty Name",
      ]).timeout(const Duration(seconds: 3));

      if (res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty) {
        final lines = (res.stdout as String).split(RegExp(r'\r?\n'));
        final comRegex = RegExp(r'\((COM\d+)\)', caseSensitive: false);
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final match = comRegex.firstMatch(trimmed);
          if (match == null) continue;
          final portId = match.group(1)!.toUpperCase();
          final isEsp = _espChipRegex.hasMatch(trimmed);
          if (isEsp && seenPorts.add(portId)) {
            ports.add(UsbComPort(
              port: portId,
              friendlyName: trimmed,
              isEspBridge: true,
            ));
          }
        }
      }
    } catch (e) {
      debugPrint('[UsbFlashService] PnP COM query error: $e');
    }

    return ports;
  }

  /// Resolves standalone `esptool.exe` relative to executable & flutter assets.
  Future<String?> findEsptoolPath() async {
    if (kIsWeb || !Platform.isWindows) return null;

    final exeDir = p.dirname(Platform.resolvedExecutable);
    final candidates = <String>[
      p.join(exeDir, 'tools', 'esptool.exe'),
      p.join(exeDir, 'data', 'flutter_assets', 'windows', 'runner', 'tools', 'esptool.exe'),
      p.join(Directory.current.path, 'tools', 'esptool.exe'),
      p.join(Directory.current.path, 'windows', 'runner', 'tools', 'esptool.exe'),
      p.join(Directory.current.path, 'flutter_app', 'windows', 'runner', 'tools', 'esptool.exe'),
      p.join(Platform.environment['USERPROFILE'] ?? '', '.platformio', 'packages', 'tool-esptool', 'esptool.exe'),
    ];

    for (final candidate in candidates) {
      if (candidate.isNotEmpty && File(candidate).existsSync()) {
        return candidate;
      }
    }
    return null;
  }

  /// Checks locally built PlatformIO factory image first when targeting 4" or 7" edition
  /// if the selected GitHub release hasn't uploaded a variant binary yet.
  File? _findLocalBuiltFactoryFallback(Esp32HardwareTarget target) {
    final targetName = target.factoryFileName;
    final pioEnv = target.pioEnvName;
    final candidates = <String>[
      p.join(Directory.current.path, 'esp32_firmware', '.pio', 'build', pioEnv, targetName),
      p.join(Directory.current.path, '..', 'esp32_firmware', '.pio', 'build', pioEnv, targetName),
    ];
    for (final c in candidates) {
      final f = File(c);
      if (f.existsSync() && f.lengthSync() > 100000) {
        return f;
      }
    }
    return null;
  }

  /// Downloads BOTH `factory.bin` and `ota.bin` for [release] + [target], verifies integrity,
  /// releases any active Serial handle on [port], flashes at `921600` (with automatic `115200` fallback),
  /// and returns plain-English diagnostics on failure.
  Future<UsbFlashResult> flashFirmwareViaUsb({
    required String port,
    required GithubRelease release,
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
    required void Function(double progress, String logLine) onProgress,
  }) async {
    _isFlashingNow = true;
    final logs = <String>[];
    void log(double prog, String msg) {
      logs.add(msg);
      onProgress(prog, msg);
    }

    try {
      // Pre-Flight Check 1: Verify esptool.exe exists
      final esptoolPath = await findEsptoolPath();
      if (esptoolPath == null) {
        const err = 'Bundled esptool.exe is missing. Reinstall the RivSweep GCS Windows package.';
        log(0.0, 'ERROR: $err');
        return UsbFlashResult(success: false, errorBanner: err, logs: logs);
      }
      log(0.04, 'Pre-Flight: Using esptool at $esptoolPath');

      // Step 2: Download BOTH factory & OTA assets over internet (or load from offline cache)
      File? factoryFile;
      final factoryAsset = release.factoryAssetFor(hardwareTarget);
      if (factoryAsset != null) {
        log(0.08, 'Preparing ${factoryAsset.name} (${release.tagName})...');
        try {
          factoryFile = await GithubReleaseService.instance.downloadAsset(
            tagName: release.tagName,
            asset: factoryAsset,
            onProgress: (p) {
              onProgress(0.08 + (p * 0.08), 'Downloading factory image: ${(p * 100).toStringAsFixed(0)}%');
            },
          );
        } catch (e) {
          log(-1, 'Factory asset download note: $e');
        }
      }
      if (factoryFile == null || !factoryFile.existsSync() || factoryFile.lengthSync() <= 100000) {
        final localBuilt = _findLocalBuiltFactoryFallback(hardwareTarget);
        if (localBuilt != null) {
          factoryFile = localBuilt;
          log(0.14, 'Using local compiled ${hardwareTarget.shortLabel} factory image: ${localBuilt.path}');
        }
      }

      // Also cache matching OTA binary silently for later offline river updates
      final otaAsset = release.otaAssetFor(hardwareTarget);
      if (otaAsset != null) {
        try {
          await GithubReleaseService.instance.downloadAsset(
            tagName: release.tagName,
            asset: otaAsset,
            onProgress: (p) {
              onProgress(0.16 + (p * 0.04), 'Caching OTA binary: ${(p * 100).toStringAsFixed(0)}%');
            },
          );
        } catch (e) {
          log(-1, 'Optional OTA cache skipped: $e');
        }
      }

      // Pre-Flight Check 2: Binary size > 100 KB integrity check
      if (factoryFile == null || !factoryFile.existsSync() || factoryFile.lengthSync() <= 100000) {
        const err =
            'Firmware image is missing or incomplete (<100 KB). Connect to Wi-Fi/internet and click Download Offline or Sync Releases first.';
        log(0.0, 'ERROR: $err');
        return UsbFlashResult(success: false, errorBanner: err, logs: logs);
      }

      // Pre-Flight Check 3: Close active COM handle cleanly + 300ms settle
      log(0.21, 'Releasing any open serial session on $port...');
      await BoatSerialService.instance.close();
      await Future.delayed(const Duration(milliseconds: 300));

      // Flash at 921600 baud first, auto-fallback to 115200 if sync fails
      var runRes = await _runEsptoolProcess(
        esptoolPath: esptoolPath,
        port: port,
        baud: 921600,
        binPath: factoryFile.path,
        onLine: (prog, line) => log(prog, line),
      );

      if (!runRes.$1) {
        log(0.24, '921600 baud failed — automatically retrying at 115200 baud...');
        await Future.delayed(const Duration(milliseconds: 300));
        runRes = await _runEsptoolProcess(
          esptoolPath: esptoolPath,
          port: port,
          baud: 115200,
          binPath: factoryFile.path,
          onLine: (prog, line) => log(prog, line),
        );
      }

      if (runRes.$1) {
        log(1.0, 'Firmware Installed! Connecting ESP32 to Computer...');
        return UsbFlashResult(success: true, logs: logs);
      }

      final friendlyErr = _humanizeEsptoolError(port, runRes.$2, logs);
      log(0.0, 'FAILED: $friendlyErr');
      return UsbFlashResult(success: false, errorBanner: friendlyErr, logs: logs);
    } finally {
      _isFlashingNow = false;
    }
  }

  /// Backward-compatible wrapper preserving previous callers.
  Future<bool> flashFactoryFirmware({
    required String port,
    required int baud,
    required GithubRelease release,
    required void Function(double progress, String logLine) onProgress,
  }) async {
    final res = await flashFirmwareViaUsb(
      port: port,
      release: release,
      onProgress: onProgress,
    );
    return res.success;
  }

  Future<(bool, int)> _runEsptoolProcess({
    required String esptoolPath,
    required String port,
    required int baud,
    required String binPath,
    required void Function(double prog, String line) onLine,
  }) async {
    try {
      final process = await Process.start(
        esptoolPath,
        [
          '--chip',
          'esp32',
          '--port',
          port,
          '--baud',
          baud.toString(),
          '--before',
          'default_reset',
          '--after',
          'hard_reset',
          'write_flash',
          '-z',
          '0x0',
          binPath,
        ],
        runInShell: false,
      );

      final progressRegex = RegExp(r'\(([0-9]+)\s*%\)');
      bool sawSuccessMarker = false;

      void handleLine(String line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;

        final match = progressRegex.firstMatch(trimmed);
        if (match != null) {
          final pct = int.tryParse(match.group(1)!) ?? 0;
          final normalizedProg = 0.25 + ((pct / 100.0) * 0.70);
          onLine(normalizedProg.clamp(0.25, 0.95), trimmed);
        } else {
          onLine(-1, trimmed);
        }

        if (trimmed.contains('Hash of data verified') ||
            trimmed.contains('Leaving... Hard resetting')) {
          sawSuccessMarker = true;
        }
      }

      final outDone = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(handleLine)
          .asFuture<void>();
      final errDone = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(handleLine)
          .asFuture<void>();

      final exitCode = await process.exitCode;
      await Future.wait([outDone, errDone]);
      return (exitCode == 0 || sawSuccessMarker, exitCode);
    } catch (e) {
      onLine(-1, 'USB Flash Process Exception: $e');
      return (false, -1);
    }
  }

  String _humanizeEsptoolError(String port, int exitCode, List<String> logs) {
    final joined = logs.join('\n').toLowerCase();
    if (joined.contains('access is denied') ||
        joined.contains('could not open port') ||
        joined.contains('permissionerror') ||
        joined.contains('in use')) {
      return 'Close Arduino IDE / Serial Monitor using $port, then click Flash again.';
    }
    if (joined.contains('timed out waiting for packet header') ||
        joined.contains('failed to connect') ||
        joined.contains('wrong boot mode')) {
      return 'Hold the BOOT button on the ESP32 while clicking Flash again.';
    }
    if (joined.contains('no serial data received') ||
        joined.contains('filenotfounderror')) {
      return 'Check USB data cable (not charge-only) on $port and retry.';
    }
    return 'esptool exited with code $exitCode on $port. Expand terminal log for details.';
  }
}
