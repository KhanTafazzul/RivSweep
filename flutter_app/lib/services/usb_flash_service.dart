import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'board_detector_service.dart';
import 'github_release_service.dart';
import 'serial_service.dart';

class UsbComPort {
  final String port;
  final String friendlyName;
  final String pnpDeviceId;
  final String? vid;
  final String? pid;
  final bool isNativeEspUsb;
  final bool isEspBridge;

  const UsbComPort({
    required this.port,
    required this.friendlyName,
    this.pnpDeviceId = '',
    this.vid,
    this.pid,
    this.isNativeEspUsb = false,
    this.isEspBridge = true,
  });

  @override
  String toString() => friendlyName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UsbComPort &&
          runtimeType == other.runtimeType &&
          port == other.port &&
          pnpDeviceId == other.pnpDeviceId;

  @override
  int get hashCode => Object.hash(port, pnpDeviceId);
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
    r'CP210|CH340|CH910|FTDI|USB Serial|Silicon Labs|USB-SERIAL|UART|ESP32',
    caseSensitive: false,
  );
  static final RegExp _espressifVidRegex = RegExp(r'VID_303A', caseSensitive: false);
  static final RegExp _uartBridgeVidRegex = RegExp(r'VID_10C4|VID_1A86|VID_0403', caseSensitive: false);

  // Live 2-Second UsbPortWatcher State
  final ValueNotifier<List<UsbComPort>> detectedPortsNotifier = ValueNotifier([]);
  final ValueNotifier<UsbComPort?> activePortNotifier = ValueNotifier(null);
  Timer? _watcherTimer;
  bool _isScanning = false;
  bool _isFlashingNow = false;
  Process? _activeEsptoolProcess;

  List<UsbComPort> get detectedPorts => detectedPortsNotifier.value;
  UsbComPort? get activePort => activePortNotifier.value;
  bool get isUsbEsp32Connected => activePortNotifier.value != null;
  bool get isFlashing => _isFlashingNow;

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
    if (kIsWeb ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return detectedPortsNotifier.value;
    }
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
      } else if (current == null) {
        activePortNotifier.value = discovered.first;
      } else {
        final match = discovered.cast<UsbComPort?>().firstWhere(
              (d) => d!.port == current.port,
              orElse: () => null,
            );
        if (match == null) {
          // Port disappeared or hot-swapped to a new COM number
          activePortNotifier.value = discovered.first;
        } else if (match.pnpDeviceId != current.pnpDeviceId ||
            match.friendlyName != current.friendlyName) {
          // Different hardware plugged into same COM port -> emit change for re-probe
          activePortNotifier.value = match;
        }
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
        r'Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match "\(COM\d+\)" } | ForEach-Object { $_.Name + "|" + $_.PNPDeviceID }',
      ]).timeout(const Duration(seconds: 3));

      if (res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty) {
        final lines = (res.stdout as String).split(RegExp(r'\r?\n'));
        final comRegex = RegExp(r'\((COM\d+)\)', caseSensitive: false);
        final vidRegex = RegExp(r'VID_([0-9A-F]{4})', caseSensitive: false);
        final pidRegex = RegExp(r'PID_([0-9A-F]{4})', caseSensitive: false);

        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          final parts = trimmed.split('|');
          final friendlyName = parts.first.trim();
          final pnpId = parts.length > 1 ? parts.sublist(1).join('|').trim() : '';

          final match = comRegex.firstMatch(friendlyName);
          if (match == null) continue;
          final portId = match.group(1)!.toUpperCase();

          final bool isNativeEsp = _espressifVidRegex.hasMatch(pnpId);
          final bool isBridgeVid = _uartBridgeVidRegex.hasMatch(pnpId);
          final bool isEsp = isNativeEsp || isBridgeVid || _espChipRegex.hasMatch(friendlyName);

          if (isEsp && seenPorts.add(portId)) {
            ports.add(UsbComPort(
              port: portId,
              friendlyName: friendlyName,
              pnpDeviceId: pnpId,
              vid: vidRegex.firstMatch(pnpId)?.group(1)?.toUpperCase(),
              pid: pidRegex.firstMatch(pnpId)?.group(1)?.toUpperCase(),
              isNativeEspUsb: isNativeEsp,
              isEspBridge: !isNativeEsp,
            ));
          }
        }
        // Prefer native Espressif VID_303A devices first if multiple COM ports exist
        ports.sort((a, b) {
          if (a.isNativeEspUsb != b.isNativeEspUsb) {
            return a.isNativeEspUsb ? -1 : 1;
          }
          return a.port.compareTo(b.port);
        });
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
  /// or exact detected chip slug when cached locally on disk.
  File? _findLocalBuiltFactoryFallback(
    String variantSlug,
    Esp32HardwareTarget target,
  ) {
    final slug = GithubRelease.normalizeVariantSlug(variantSlug);
    final fileNames = <String>{
      if (slug == 'esp32') target.factoryFileName,
      'rivsweep-$slug-factory.bin',
    };
    final pioEnvs = <String>{
      if (slug == 'esp32') target.pioEnvName,
      slug == 'esp32' ? 'esp32dev' : slug,
    };

    for (final pioEnv in pioEnvs) {
      for (final fileName in fileNames) {
        final candidates = <String>[
          p.join(Directory.current.path, 'esp32_firmware', 'release_assets', fileName),
          p.join(Directory.current.path, '..', 'esp32_firmware', 'release_assets', fileName),
          p.join(Directory.current.path, 'esp32_firmware', '.pio', 'build', pioEnv, fileName),
          p.join(Directory.current.path, '..', 'esp32_firmware', '.pio', 'build', pioEnv, fileName),
        ];
        for (final c in candidates) {
          final f = File(c);
          if (f.existsSync() && f.lengthSync() > 100000) {
            return f;
          }
        }
      }
    }
    return null;
  }

  /// Validates whether [release] (or local offline cache when [preferOfflineCacheOnly]) can
  /// supply a merged factory image strictly matching [variantSlug] (`esp32`, `esp32s3`, etc.).
  Future<String?> validateVariantBinaryAvailability({
    required GithubRelease release,
    required String variantSlug,
    required String variantLabel,
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
    bool preferOfflineCacheOnly = false,
  }) async {
    final slug = GithubRelease.normalizeVariantSlug(variantSlug);
    final asset = release.factoryAssetForVariant(slug, hardwareTarget: hardwareTarget);
    if (asset != null) return null;

    if (preferOfflineCacheOnly) {
      final cached = await GithubReleaseService.instance.findCachedFactoryForVariant(
        slug,
        preferredTagName: release.tagName,
        hardwareTarget: hardwareTarget,
      );
      if (cached != null) return null;
      final local = _findLocalBuiltFactoryFallback(slug, hardwareTarget);
      if (local != null) return null;
    } else if (slug == 'esp32' && _findLocalBuiltFactoryFallback(slug, hardwareTarget) != null) {
      return null;
    }

    return 'No firmware build found for $variantLabel in this release. Select a release that includes $slug.';
  }

  /// Downloads BOTH `rivsweep-<variant>-factory.bin` and `rivsweep-<variant>-ota.bin`
  /// (or loads from offline cache when [preferOfflineCacheOnly]), verifies integrity,
  /// closes any active Serial handle on [port], flashes strictly over USB wire using
  /// `esptool v5` (`--chip <variant> write-flash --flash-size detect -z 0x0`) at `921600`
  /// (with automatic `115200` baud fallback), and returns plain-English diagnostics.
  Future<UsbFlashResult> flashFirmwareViaUsb({
    required String port,
    required GithubRelease release,
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
    String? detectedVariantSlug,
    String? detectedVariantLabel,
    bool preferOfflineCacheOnly = false,
    bool forceRedownload = false,
    required void Function(double progress, String logLine) onProgress,
  }) async {
    _isFlashingNow = true;
    final logs = <String>[];
    void log(double prog, String msg) {
      logs.add(msg);
      onProgress(prog, msg);
    }

    try {
      final manualOverride = BoardDetectorService.instance.manualChipSlug;
      var detectedBoard = BoardDetectorService.instance.usbBoard;
      if (manualOverride == null &&
          (detectedVariantSlug == null || detectedVariantSlug.isEmpty) &&
          (detectedBoard == null || detectedBoard.comPort != port || !detectedBoard.isProbedFromEsptool)) {
        log(0.02, 'Probing exact ESP32 chip variant on $port...');
        detectedBoard = await BoardDetectorService.instance.probeBoardVariant(port);
      }

      final String variantSlug = GithubRelease.normalizeVariantSlug(
        detectedVariantSlug ?? manualOverride ?? detectedBoard?.chipVariantSlug ?? 'esp32',
      );
      final String variantLabel = detectedVariantLabel ??
          (manualOverride != null
              ? BoardDetectorService.normalizeChipVariant(manualOverride).$2
              : (detectedBoard?.displayModelLabel ?? variantSlug.toUpperCase()));

      // Pre-Flight Check 0: Verify release contains an exact build for this chip variant
      final missingErr = await validateVariantBinaryAvailability(
        release: release,
        variantSlug: variantSlug,
        variantLabel: variantLabel,
        hardwareTarget: hardwareTarget,
        preferOfflineCacheOnly: preferOfflineCacheOnly,
      );
      if (missingErr != null) {
        log(0.0, 'ERROR: $missingErr');
        return UsbFlashResult(success: false, errorBanner: missingErr, logs: logs);
      }

      // Pre-Flight Check 1: Verify esptool.exe exists
      final esptoolPath = await findEsptoolPath();
      if (esptoolPath == null) {
        const err = 'Bundled esptool.exe is missing. Reinstall the RivSweep GCS Windows package.';
        log(0.0, 'ERROR: $err');
        return UsbFlashResult(success: false, errorBanner: err, logs: logs);
      }
      log(0.04, 'Pre-Flight: $variantLabel ($variantSlug) via esptool at $esptoolPath');

      // Step 2: Resolve BOTH variant factory binary & offline OTA binary
      File? factoryFile;
      if (preferOfflineCacheOnly) {
        factoryFile = await GithubReleaseService.instance.findCachedFactoryForVariant(
          variantSlug,
          preferredTagName: release.tagName,
          hardwareTarget: hardwareTarget,
        );
        if (factoryFile != null) {
          log(0.14, 'Using cached $variantLabel factory image: ${p.basename(factoryFile.path)}');
        }
      }

      final factoryAsset = release.factoryAssetForVariant(
        variantSlug,
        hardwareTarget: hardwareTarget,
      );
      if (factoryFile == null && factoryAsset != null) {
        log(0.08, 'Preparing ${factoryAsset.name} (${release.tagName})...');
        try {
          factoryFile = await GithubReleaseService.instance.downloadAsset(
            tagName: release.tagName,
            asset: factoryAsset,
            forceRefresh: forceRedownload,
            onProgress: (p) {
              onProgress(
                0.08 + (p * 0.08),
                '1/3 Preparing $variantLabel binary (${(p * 100).toStringAsFixed(0)}%)...',
              );
            },
          );
        } catch (e) {
          log(-1, 'Factory asset download note: $e');
        }
      }
      if (factoryFile == null || !factoryFile.existsSync() || factoryFile.lengthSync() <= 100000) {
        final localBuilt = _findLocalBuiltFactoryFallback(variantSlug, hardwareTarget);
        if (localBuilt != null) {
          factoryFile = localBuilt;
          log(0.14, 'Using local compiled $variantLabel factory image: ${localBuilt.path}');
        }
      }

      // Cache matching OTA binary silently in ApplicationSupportDirectory/firmware_cache/<tag>/
      final otaAsset = release.otaAssetForVariant(
        variantSlug,
        hardwareTarget: hardwareTarget,
      );
      if (!preferOfflineCacheOnly && otaAsset != null) {
        try {
          await GithubReleaseService.instance.downloadAsset(
            tagName: release.tagName,
            asset: otaAsset,
            forceRefresh: forceRedownload,
            onProgress: (p) {
              onProgress(0.16 + (p * 0.04), 'Caching ${otaAsset.name}: ${(p * 100).toStringAsFixed(0)}%');
            },
          );
        } catch (e) {
          log(-1, 'Optional OTA cache skipped: $e');
        }
      }

      // Pre-Flight Check 2: Binary size > 100 KB integrity check
      if (factoryFile == null || !factoryFile.existsSync() || factoryFile.lengthSync() <= 100000) {
        final err =
            'Firmware image for $variantLabel ($variantSlug) is missing or incomplete (<100 KB). Sync Releases online first.';
        log(0.0, 'ERROR: $err');
        return UsbFlashResult(success: false, errorBanner: err, logs: logs);
      }

      // Pre-Flight Check 3: Close active COM handle cleanly + 250ms settle
      log(0.21, 'Releasing any open serial session on $port...');
      await BoatSerialService.instance.close();
      await Future.delayed(const Duration(milliseconds: 250));

      // Flash at 921600 baud first, auto-fallback to 115200 ONLY on serial sync/timeout errors
      log(0.23, '2/3 Flashing $variantLabel via USB $port (921600 baud)...');
      var runRes = await _runEsptoolProcess(
        esptoolPath: esptoolPath,
        chipSlug: variantSlug,
        port: port,
        baud: 921600,
        binPath: factoryFile.path,
        onLine: (prog, line) => log(prog, line),
      );

      if (!runRes.$1 && _isSerialSyncOrTimeoutError(runRes.$2, logs)) {
        log(0.24, '921600 baud sync failed — retrying cleanly at 115200 baud...');
        await Future.delayed(const Duration(milliseconds: 250));
        runRes = await _runEsptoolProcess(
          esptoolPath: esptoolPath,
          chipSlug: variantSlug,
          port: port,
          baud: 115200,
          binPath: factoryFile.path,
          onLine: (prog, line) => log(prog, line),
        );
      } else if (!runRes.$1 && manualOverride == null) {
        final actualSlug = parseActualChipSlugFromError(logs);
        if (actualSlug != null && actualSlug != variantSlug) {
          final actualLabel = BoardDetectorService.normalizeChipVariant(actualSlug).$2;
          log(0.22, 'Silicon reported $actualLabel — auto-switching from $variantLabel ($variantSlug) to $actualSlug...');
          final retryErr = await validateVariantBinaryAvailability(
            release: release,
            variantSlug: actualSlug,
            variantLabel: actualLabel,
            hardwareTarget: hardwareTarget,
            preferOfflineCacheOnly: preferOfflineCacheOnly,
          );
          if (retryErr != null) {
            log(0.0, 'ERROR: $retryErr');
            return UsbFlashResult(success: false, errorBanner: retryErr, logs: logs);
          }
          File? altFactory = _findLocalBuiltFactoryFallback(actualSlug, hardwareTarget);
          final altAsset = release.factoryAssetForVariant(actualSlug, hardwareTarget: hardwareTarget);
          if (altFactory == null && altAsset != null) {
            altFactory = await GithubReleaseService.instance.downloadAsset(
              tagName: release.tagName,
              asset: altAsset,
              forceRefresh: forceRedownload,
              onProgress: (p) => onProgress(0.08 + (p * 0.12), 'Downloading $actualLabel binary (${(p * 100).round()}%)...'),
            );
          }
          if (altFactory != null && altFactory.existsSync() && altFactory.lengthSync() > 100000) {
            await Future.delayed(const Duration(milliseconds: 250));
            runRes = await _runEsptoolProcess(
              esptoolPath: esptoolPath,
              chipSlug: actualSlug,
              port: port,
              baud: 921600,
              binPath: altFactory.path,
              onLine: (prog, line) => log(prog, line),
            );
            if (!runRes.$1 && _isSerialSyncOrTimeoutError(runRes.$2, logs)) {
              await Future.delayed(const Duration(milliseconds: 250));
              runRes = await _runEsptoolProcess(
                esptoolPath: esptoolPath,
                chipSlug: actualSlug,
                port: port,
                baud: 115200,
                binPath: altFactory.path,
                onLine: (prog, line) => log(prog, line),
              );
            }
          }
        }
      }

      if (runRes.$1) {
        log(0.96, '3/3 Connecting Boat to Computer...');
        return UsbFlashResult(success: true, logs: logs);
      }

      final friendlyErr = _humanizeEsptoolError(port, runRes.$2, logs);
      log(0.0, 'FAILED: $friendlyErr');
      return UsbFlashResult(success: false, errorBanner: friendlyErr, logs: logs);
    } catch (e) {
      final err = 'USB flash interrupted on $port: $e';
      log(0.0, 'FAILED: $err');
      return UsbFlashResult(success: false, errorBanner: err, logs: logs);
    } finally {
      try {
        _activeEsptoolProcess?.kill();
      } catch (_) {}
      _activeEsptoolProcess = null;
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
    required String chipSlug,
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
          chipSlug,
          '--port',
          port,
          '--baud',
          baud.toString(),
          '--before',
          'default-reset',
          '--after',
          'hard-reset',
          'write-flash',
          '--flash-size',
          'detect',
          '-z',
          '0x0',
          binPath,
        ],
        runInShell: false,
      );
      _activeEsptoolProcess = process;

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

      final exitCode = await process.exitCode.timeout(
        const Duration(seconds: 120),
        onTimeout: () {
          try {
            process.kill();
          } catch (_) {}
          onLine(-1, 'esptool timed out after 120s and was terminated.');
          return -2;
        },
      );
      await Future.wait([outDone, errDone]).timeout(
        const Duration(seconds: 3),
        onTimeout: () => [],
      );
      return (exitCode == 0 || sawSuccessMarker, exitCode);
    } catch (e) {
      onLine(-1, 'USB Flash Process Exception: $e');
      return (false, -1);
    } finally {
      _activeEsptoolProcess = null;
    }
  }

  void cancelActiveFlash() {
    final proc = _activeEsptoolProcess;
    if (proc != null) {
      try {
        proc.kill();
      } catch (_) {}
      _activeEsptoolProcess = null;
    }
  }

  /// Parses actual silicon chip slug when esptool reports
  /// e.g. `This chip is ESP32-S3, not ESP32. Wrong chip argument?`.
  static String? parseActualChipSlugFromError(List<String> logs) {
    final joined = logs.join('\n');
    final match = RegExp(r'This chip is\s+(ESP32[^\s,\.]*)', caseSensitive: false).firstMatch(joined);
    if (match == null) return null;
    final rawChip = match.group(1);
    if (rawChip == null || rawChip.trim().isEmpty) return null;
    return BoardDetectorService.normalizeChipVariant(rawChip).$1;
  }

  /// Only retry at 115200 baud for genuine serial sync / timeout / packet errors.
  /// Never retries on `Wrong chip argument`, missing files, or locked COM ports.
  bool _isSerialSyncOrTimeoutError(int exitCode, List<String> logs) {
    final joined = logs.join('\n').toLowerCase();
    if (joined.contains('wrong chip') ||
        joined.contains('this chip is ') ||
        joined.contains('no such file') ||
        joined.contains('does not exist') ||
        joined.contains('access is denied') ||
        joined.contains('could not open port') ||
        joined.contains('permissionerror')) {
      return false;
    }
    return joined.contains('timed out') ||
        joined.contains('failed to connect') ||
        joined.contains('no serial data') ||
        joined.contains('invalid head of packet') ||
        joined.contains('packet header') ||
        joined.contains('sync');
  }

  String _humanizeEsptoolError(String port, int exitCode, List<String> logs) {
    final joined = logs.join('\n').toLowerCase();
    if (joined.contains('wrong chip') || joined.contains('this chip is ')) {
      return 'Chip mismatch on $port. Select the matching Chip Variant in the dropdown above and click Retry Flash.';
    }
    if (joined.contains('access is denied') ||
        joined.contains('could not open port') ||
        joined.contains('permissionerror') ||
        joined.contains('in use')) {
      return 'Close Arduino IDE / Serial Monitor using $port, then click Retry Flash.';
    }
    if (joined.contains('timed out waiting for packet header') ||
        joined.contains('failed to connect') ||
        joined.contains('wrong boot mode')) {
      return 'Hold the BOOT button on the ESP32 and click Retry Flash.';
    }
    if (joined.contains('no serial data received') ||
        joined.contains('filenotfounderror')) {
      return 'Check USB data cable (not charge-only) on $port and click Retry Flash.';
    }
    return 'esptool exited with code $exitCode on $port. Expand log or click Retry Flash.';
  }
}
