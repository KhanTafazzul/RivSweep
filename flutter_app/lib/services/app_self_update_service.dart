import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'github_release_service.dart';

class AppSelfUpdateService {
  static const String kAppInstalledVersion = '1.3.0';

  static final AppSelfUpdateService instance = AppSelfUpdateService._internal();
  AppSelfUpdateService._internal();

  /// Reactive notifier updated whenever a newer GitHub Release exists for Windows/Android.
  final ValueNotifier<GithubRelease?> availableUpdateNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isCheckingNotifier = ValueNotifier(false);

  GithubRelease? get availableUpdate => availableUpdateNotifier.value;

  /// Fetches GitHub releases and updates [availableUpdateNotifier] if newer version exists.
  Future<GithubRelease?> checkForUpdate({bool forceRefresh = true}) async {
    isCheckingNotifier.value = true;
    try {
      final releases = await GithubReleaseService.instance.fetchReleases(
        forceRefresh: forceRefresh,
      );
      if (releases.isEmpty) {
        availableUpdateNotifier.value = null;
        return null;
      }
      final latest = releases.first;
      if (isAppUpdateAvailable(latest)) {
        availableUpdateNotifier.value = latest;
        return latest;
      }
      availableUpdateNotifier.value = null;
      return null;
    } finally {
      isCheckingNotifier.value = false;
    }
  }

  /// Determines if a newer version of the GCS App is published on GitHub.
  bool isAppUpdateAvailable(GithubRelease? latestRelease) {
    if (latestRelease == null) return false;
    final latestVer = latestRelease.cleanVersion;
    return _compareSemVer(latestVer, kAppInstalledVersion) > 0;
  }

  /// Compares semantic version strings e.g. "1.3.0" vs "1.2.0".
  /// Returns > 0 if v1 > v2, < 0 if v1 < v2, and 0 if equal.
  int _compareSemVer(String v1, String v2) {
    final parts1 = v1.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final parts2 = v2.split('.').map((p) => int.tryParse(p) ?? 0).toList();

    for (int i = 0; i < 3; i++) {
      final p1 = i < parts1.length ? parts1[i] : 0;
      final p2 = i < parts2.length ? parts2[i] : 0;
      if (p1 != p2) return p1.compareTo(p2);
    }
    return 0;
  }

  /// Downloads and launches the native app updater (1-Click EXE on Windows, 1-Click APK on Android).
  Future<bool> updateApp({
    required GithubRelease release,
    required void Function(double progress, String status) onProgress,
  }) async {
    try {
      if (Platform.isWindows) {
        final winAsset = release.windowsAppAsset;
        if (winAsset == null) {
          onProgress(0.0, 'No Windows executable found in GitHub release assets.');
          return false;
        }

        onProgress(0.05, 'Downloading ${winAsset.name}...');
        final file = await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: winAsset,
          forceRefresh: true,
          onProgress: (p) => onProgress(p * 0.9, 'Downloading: ${(p * 100).toStringAsFixed(0)}%'),
        );

        onProgress(0.95, 'Launching new Windows version & exiting old instance...');
        await Future.delayed(const Duration(milliseconds: 400));

        await Process.start(file.path, [], mode: ProcessStartMode.detached);
        exit(0);
      } else if (Platform.isAndroid) {
        final androidAsset = release.androidAppAsset;
        if (androidAsset == null) {
          onProgress(0.0, 'No Android APK found in GitHub release assets.');
          return false;
        }

        onProgress(0.05, 'Downloading ${androidAsset.name}...');
        final file = await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: androidAsset,
          forceRefresh: true,
          onProgress: (p) => onProgress(p * 0.92, 'Downloading APK: ${(p * 100).toStringAsFixed(0)}%'),
        );

        if (!file.existsSync() || file.lengthSync() < 500000) {
          onProgress(0.0, 'Downloaded APK is incomplete. Check internet and retry.');
          return false;
        }

        onProgress(0.98, 'Launching Android Installer...');
        final openResult = await OpenFilex.open(
          file.path,
          type: 'application/vnd.android.package-archive',
        );

        if (openResult.type == ResultType.permissionDenied) {
          onProgress(
            0.0,
            'Allow "Install unknown apps" permission for RivSweep GCS in Android Settings, then tap Install again.',
          );
          return false;
        }
        if (openResult.type != ResultType.done) {
          onProgress(0.0, 'Could not trigger installer: ${openResult.message}');
          return false;
        }
        onProgress(1.0, 'Package installer opened!');
        return true;
      } else {
        onProgress(0.0, 'Self-update is supported on Windows and Android.');
        return false;
      }
    } catch (e) {
      debugPrint('[AppSelfUpdateService] Error: $e');
      onProgress(0.0, 'Update failed: $e');
      return false;
    }
  }

  @visibleForTesting
  void setAvailableUpdateForTest(GithubRelease? release) {
    availableUpdateNotifier.value = release;
  }
}
