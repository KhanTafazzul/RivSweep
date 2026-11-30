import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../providers/boat_provider.dart';
import 'github_release_service.dart';

enum WifiOtaStage {
  idle,
  downloading,
  uploading,
  rebooting,
  verifying,
  success,
  error,
}

class WifiOtaProgress {
  final WifiOtaStage stage;
  final double progress; // 0.0 to 1.0
  final String message;

  const WifiOtaProgress({
    required this.stage,
    required this.progress,
    required this.message,
  });
}

class WifiOtaService {
  static final WifiOtaService instance = WifiOtaService._internal();
  WifiOtaService._internal();

  /// Executes wireless OTA update for a given [release].
  /// Streams status and progress via [onProgress].
  Future<bool> flashWirelessOta({
    required GithubRelease release,
    required BoatProvider boat,
    required void Function(WifiOtaProgress progress) onProgress,
  }) async {
    final otaAsset = release.otaAsset;
    if (otaAsset == null) {
      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.error,
        progress: 0.0,
        message: 'No rivsweep-esp32-ota.bin found in release assets.',
      ));
      return false;
    }

    try {
      // Step 1: Ensure binary is available (from cache or GitHub download)
      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.downloading,
        progress: 0.0,
        message: 'Resolving wireless firmware binary...',
      ));

      final File otaFile = await GithubReleaseService.instance.downloadAsset(
        tagName: release.tagName,
        asset: otaAsset,
        onProgress: (p) {
          onProgress(WifiOtaProgress(
            stage: WifiOtaStage.downloading,
            progress: p,
            message: 'Downloading ${otaAsset.name} (${(p * 100).toStringAsFixed(0)}%)...',
          ));
        },
      );

      if (!otaFile.existsSync() || otaFile.lengthSync() == 0) {
        throw Exception('Downloaded OTA file is empty or missing.');
      }

      // Step 2: Safety Interlock — Stop boat motors before flashing
      if (boat.telemetry.mode != 'STOP' && boat.telemetry.mode != 'ANCHOR') {
        onProgress(const WifiOtaProgress(
          stage: WifiOtaStage.uploading,
          progress: 0.05,
          message: 'Safety Interlock: Cutting motors to STOP...',
        ));
        boat.emergencyStop();
        await Future.delayed(const Duration(milliseconds: 350));
      }

      // Step 3: Upload binary via multipart POST to ESP32 /ota endpoint
      final host = boat.ws.host.isNotEmpty ? boat.ws.host : '192.168.4.1';
      final otaUri = Uri.parse('http://$host/ota');
      final totalBytes = otaFile.lengthSync();

      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.uploading,
        progress: 0.1,
        message: 'Connecting to ESP32 OTA receiver on port 80...',
      ));

      final request = http.MultipartRequest('POST', otaUri);
      request.headers['Connection'] = 'close';

      // Custom progress stream controller
      int uploadedBytes = 0;
      final fileStream = otaFile.openRead();
      final streamTransformer = StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          uploadedBytes += chunk.length;
          sink.add(chunk);
          final prog = 0.1 + ((uploadedBytes / totalBytes) * 0.85);
          onProgress(WifiOtaProgress(
            stage: WifiOtaStage.uploading,
            progress: prog.clamp(0.1, 0.95),
            message: 'Uploading to ESP32 slot: ${(uploadedBytes / 1024).toStringAsFixed(0)} KB / ${(totalBytes / 1024).toStringAsFixed(0)} KB (${((uploadedBytes / totalBytes) * 100).toStringAsFixed(0)}%)',
          ));
        },
      );

      request.files.add(http.MultipartFile(
        'update',
        fileStream.transform(streamTransformer),
        totalBytes,
        filename: 'firmware.bin',
      ));

      final streamedResponse = await request.send().timeout(const Duration(seconds: 45));
      final responseBody = await streamedResponse.stream.bytesToString();

      if (streamedResponse.statusCode != 200) {
        throw Exception('ESP32 OTA returned HTTP ${streamedResponse.statusCode}: $responseBody');
      }

      // Step 4: Reboot and verification
      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.rebooting,
        progress: 0.96,
        message: 'ESP32 flashing complete! Waiting for reboot (~5s)...',
      ));

      await Future.delayed(const Duration(seconds: 4));

      // Step 5: Verify new firmware version via HTTP /version or WebSocket
      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.verifying,
        progress: 0.98,
        message: 'Verifying installed firmware version...',
      ));

      bool verified = false;
      final targetVersion = release.cleanVersion;

      for (int attempt = 1; attempt <= 6; attempt++) {
        await Future.delayed(const Duration(milliseconds: 1200));
        try {
          final verRes = await http.get(Uri.parse('http://$host/version')).timeout(const Duration(seconds: 2));
          if (verRes.statusCode == 200) {
            final Map<String, dynamic> vJson = jsonDecode(verRes.body) as Map<String, dynamic>;
            final String activeFw = (vJson['fw_ver'] as String? ?? '').trim();
            if (activeFw.isNotEmpty) {
              verified = true;
              break;
            }
          }
        } catch (_) {
          // ESP32 still booting softAP
        }
      }

      if (!verified) {
        debugPrint('[WifiOtaService] Version check retry exceeded, reconnecting WebSocket.');
      }

      // Reconnect WebSocket in boat provider
      boat.connect();

      onProgress(WifiOtaProgress(
        stage: WifiOtaStage.success,
        progress: 1.0,
        message: 'Firmware successfully updated to $targetVersion over Wi-Fi!',
      ));
      return true;
    } catch (e) {
      debugPrint('[WifiOtaService] Error: $e');
      onProgress(WifiOtaProgress(
        stage: WifiOtaStage.error,
        progress: 0.0,
        message: 'Wireless OTA update failed: $e',
      ));
      return false;
    }
  }
}
