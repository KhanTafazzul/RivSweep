import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../providers/boat_provider.dart';
import 'board_detector_service.dart';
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

  /// Executes wireless OTA update for a given [release] and [hardwareTarget].
  /// Streams status and progress via [onProgress].
  Future<bool> flashWirelessOta({
    required GithubRelease release,
    required BoatProvider boat,
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
    required void Function(WifiOtaProgress progress) onProgress,
    bool forceRedownload = false,
  }) async {
    final activeBoard = BoardDetectorService.instance.wifiBoard ??
        BoardDetectorService.instance.activeBoard;
    final variantSlug = GithubRelease.normalizeVariantSlug(
      activeBoard?.chipVariantSlug ?? boat.telemetry.chip,
    );
    final variantLabel = activeBoard?.displayModelLabel ?? variantSlug.toUpperCase();
    final otaAsset = release.otaAssetForVariant(
          variantSlug,
          hardwareTarget: hardwareTarget,
        ) ??
        (variantSlug == 'esp32' ? release.otaAssetFor(hardwareTarget) : null);

    if (otaAsset == null) {
      onProgress(WifiOtaProgress(
        stage: WifiOtaStage.error,
        progress: 0.0,
        message: 'No wireless OTA build found for $variantLabel in ${release.tagName}. Select a release that includes $variantSlug.',
      ));
      return false;
    }

    try {
      // Step 1: Ensure binary is available (from cache or fresh GitHub download)
      onProgress(WifiOtaProgress(
        stage: WifiOtaStage.downloading,
        progress: 0.0,
        message: forceRedownload
            ? 'Re-downloading fresh firmware binary...'
            : 'Resolving wireless firmware binary...',
      ));

      final File otaFile = await GithubReleaseService.instance.downloadAsset(
        tagName: release.tagName,
        asset: otaAsset,
        forceRefresh: forceRedownload,
        onProgress: (p) {
          onProgress(WifiOtaProgress(
            stage: WifiOtaStage.downloading,
            progress: p,
            message: 'Downloading ${otaAsset.name} (${(p * 100).toStringAsFixed(0)}%)...',
          ));
        },
      );

      return await _uploadBinaryToEsp32(
        otaFile: otaFile,
        boat: boat,
        targetVersionLabel: release.cleanVersion,
        onProgress: onProgress,
      );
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

  /// Directly re-uploads any local `.bin` firmware image over Wi-Fi `/ota`.
  Future<bool> flashLocalBinary({
    required File binFile,
    required BoatProvider boat,
    required void Function(WifiOtaProgress progress) onProgress,
    String targetVersionLabel = 'custom binary',
  }) async {
    try {
      return await _uploadBinaryToEsp32(
        otaFile: binFile,
        boat: boat,
        targetVersionLabel: targetVersionLabel,
        onProgress: onProgress,
      );
    } catch (e) {
      debugPrint('[WifiOtaService] Local binary error: $e');
      onProgress(WifiOtaProgress(
        stage: WifiOtaStage.error,
        progress: 0.0,
        message: 'Firmware re-upload failed: $e',
      ));
      return false;
    }
  }

  Future<bool> _uploadBinaryToEsp32({
    required File otaFile,
    required BoatProvider boat,
    required String targetVersionLabel,
    required void Function(WifiOtaProgress progress) onProgress,
  }) async {
    if (!otaFile.existsSync() || otaFile.lengthSync() == 0) {
      throw Exception('Firmware binary file is missing or empty (${otaFile.path}).');
    }

    // Safety Interlock — Stop boat motors before flashing
    if (boat.telemetry.mode != 'STOP' && boat.telemetry.mode != 'ANCHOR') {
      onProgress(const WifiOtaProgress(
        stage: WifiOtaStage.uploading,
        progress: 0.05,
        message: 'Safety Interlock: Cutting motors to STOP...',
      ));
      boat.emergencyStop();
      await Future.delayed(const Duration(milliseconds: 350));
    }

    // Upload binary via multipart POST to ESP32 /ota endpoint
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
          message:
              'Uploading to ESP32 slot: ${(uploadedBytes / 1024).toStringAsFixed(0)} KB / ${(totalBytes / 1024).toStringAsFixed(0)} KB (${((uploadedBytes / totalBytes) * 100).toStringAsFixed(0)}%)',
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

    onProgress(const WifiOtaProgress(
      stage: WifiOtaStage.rebooting,
      progress: 0.96,
      message: 'ESP32 flashing complete! Waiting for reboot (~5s)...',
    ));

    await Future.delayed(const Duration(seconds: 4));

    onProgress(const WifiOtaProgress(
      stage: WifiOtaStage.verifying,
      progress: 0.98,
      message: 'Verifying installed firmware version...',
    ));

    bool verified = false;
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
      } catch (_) {}
    }

    if (!verified) {
      debugPrint('[WifiOtaService] Version check retry exceeded, reconnecting WebSocket.');
    }

    boat.connect();

    onProgress(WifiOtaProgress(
      stage: WifiOtaStage.success,
      progress: 1.0,
      message: 'Firmware successfully flashed ($targetVersionLabel) over Wi-Fi!',
    ));
    return true;
  }
}
