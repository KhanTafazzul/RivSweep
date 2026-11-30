import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'github_release_service.dart';

class UsbComPort {
  final String port;
  final String friendlyName;

  const UsbComPort({required this.port, required this.friendlyName});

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

class UsbFlashService {
  static final UsbFlashService instance = UsbFlashService._internal();
  UsbFlashService._internal();

  /// Detects connected USB serial COM ports with friendly hardware names on Windows.
  Future<List<UsbComPort>> discoverComPorts() async {
    if (!Platform.isWindows) {
      return [];
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return [
        const UsbComPort(port: 'COM4', friendlyName: 'COM4 (Default / Auto)'),
        const UsbComPort(port: 'COM3', friendlyName: 'COM3 (Standard CH340)'),
      ];
    }

    final ports = <UsbComPort>[];
    try {
      // 1. Try querying PnP entities with friendly hardware descriptions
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
          if (match != null) {
            final portId = match.group(1)!.toUpperCase();
            ports.add(UsbComPort(
              port: portId,
              friendlyName: trimmed,
            ));
          }
        }
      }
    } catch (e) {
      debugPrint('[UsbFlashService] PnP COM query error: $e');
    }

    // 2. Fallback to basic serial port enumeration if PnP query was empty
    if (ports.isEmpty) {
      try {
        final res = await Process.run('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r"[System.IO.Ports.SerialPort]::GetPortNames()",
        ]).timeout(const Duration(seconds: 3));
        if (res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty) {
          final lines = (res.stdout as String).split(RegExp(r'\r?\n'));
          for (final line in lines) {
            final port = line.trim().toUpperCase();
            if (port.startsWith('COM')) {
              ports.add(UsbComPort(
                port: port,
                friendlyName: '$port — USB Serial Device',
              ));
            }
          }
        }
      } catch (e) {
        debugPrint('[UsbFlashService] Basic COM query error: $e');
      }
    }

    // 3. Fallback defaults if no hardware currently attached
    if (ports.isEmpty) {
      ports.addAll([
        const UsbComPort(port: 'COM4', friendlyName: 'COM4 (Default / Auto)'),
        const UsbComPort(port: 'COM3', friendlyName: 'COM3 (Standard CH340)'),
        const UsbComPort(port: 'COM5', friendlyName: 'COM5 (Silicon Labs CP210x)'),
      ]);
    }

    return ports;
  }

  /// Locates bundled standalone esptool.exe on Windows without requiring Python.
  Future<String?> findEsptoolPath() async {
    if (!Platform.isWindows) return null;

    final candidates = <String>[
      // 1. Next to current running executable in Release mode: <dir>/tools/esptool.exe
      p.join(p.dirname(Platform.resolvedExecutable), 'tools', 'esptool.exe'),
      // 2. Direct tools folder in working directory
      p.join(Directory.current.path, 'tools', 'esptool.exe'),
      // 3. Runner tools directory in source workspace
      p.join(Directory.current.path, 'windows', 'runner', 'tools', 'esptool.exe'),
      p.join(Directory.current.path, 'flutter_app', 'windows', 'runner', 'tools', 'esptool.exe'),
      // 4. PlatformIO tool-esptool package on user system
      p.join(Platform.environment['USERPROFILE'] ?? '', '.platformio', 'packages', 'tool-esptool', 'esptool.exe'),
    ];

    for (final candidate in candidates) {
      if (candidate.isNotEmpty && File(candidate).existsSync()) {
        return candidate;
      }
    }

    return null;
  }

  /// Flashes `rivsweep-esp32-factory.bin` directly at 0x0 via USB using standalone esptool.exe.
  Future<bool> flashFactoryFirmware({
    required String port,
    required int baud,
    required GithubRelease release,
    required void Function(double progress, String logLine) onProgress,
  }) async {
    final factoryAsset = release.factoryAsset;
    if (factoryAsset == null) {
      onProgress(0.0, 'ERROR: Release does not contain rivsweep-esp32-factory.bin asset.');
      return false;
    }

    final esptoolPath = await findEsptoolPath();
    if (esptoolPath == null) {
      onProgress(0.0, 'ERROR: Standalone esptool.exe not found in app tools bundle.');
      return false;
    }

    onProgress(0.05, 'Found bundled esptool: $esptoolPath');
    onProgress(0.08, 'Resolving factory binary (rivsweep-esp32-factory.bin)...');

    // Download or load from cache
    final factoryFile = await GithubReleaseService.instance.downloadAsset(
      tagName: release.tagName,
      asset: factoryAsset,
      onProgress: (p) {
        onProgress(0.08 + (p * 0.12), 'Downloading factory binary: ${(p * 100).toStringAsFixed(0)}%');
      },
    );

    if (!factoryFile.existsSync() || factoryFile.lengthSync() == 0) {
      onProgress(0.0, 'ERROR: Factory binary missing or empty.');
      return false;
    }

    onProgress(0.20, 'Opening serial connection on $port at $baud baud...');
    onProgress(0.22, 'Starting flash at 0x0 (Full Chip Image)...');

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
          'write-flash',
          '-z',
          '0x0',
          factoryFile.path,
        ],
        runInShell: false,
      );

      final progressRegex = RegExp(r'\(([0-9]+)\s*%\)');
      bool succeeded = false;

      void handleLine(String line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;

        final match = progressRegex.firstMatch(trimmed);
        if (match != null) {
          final pct = int.tryParse(match.group(1)!) ?? 0;
          final normalizedProg = 0.25 + ((pct / 100.0) * 0.70);
          onProgress(normalizedProg.clamp(0.25, 0.95), trimmed);
        } else {
          onProgress(-1, trimmed);
        }

        if (trimmed.contains('Hash of data verified') || trimmed.contains('Leaving... Hard resetting')) {
          succeeded = true;
        }
      }

      process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(handleLine);
      process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(handleLine);

      final exitCode = await process.exitCode;
      if (exitCode == 0 || succeeded) {
        onProgress(1.0, 'Initial firmware installed successfully! Dual-bank OTA is now active.');
        return true;
      } else {
        onProgress(0.0, 'esptool exited with code $exitCode. Please verify USB COM port and cable.');
        return false;
      }
    } catch (e) {
      onProgress(0.0, 'USB Flash Process Error: $e');
      return false;
    }
  }
}
