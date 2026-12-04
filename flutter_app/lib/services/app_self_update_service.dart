import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'github_release_service.dart';

class AppSelfUpdateService {
  static const String kAppInstalledVersion = '1.5.0';
  static const String kPendingUpdateVersionKey = 'pending_update_version';
  static const String kDismissedUpdateVersionKey = 'dismissed_app_update_version';
  static const int kMinInstallerBytes = 1000000;

  static final AppSelfUpdateService instance = AppSelfUpdateService._internal();
  AppSelfUpdateService._internal();

  /// Reactive notifier updated whenever a strictly newer GitHub App Release
  /// (with valid >1MB OS installer) exists for Windows/Android.
  final ValueNotifier<GithubRelease?> availableUpdateNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isCheckingNotifier = ValueNotifier(false);

  String? _cachedInstalledVersion;
  String? _testInstalledVersionOverride;

  GithubRelease? get availableUpdate => availableUpdateNotifier.value;

  String get installedVersion =>
      _testInstalledVersionOverride ?? _cachedInstalledVersion ?? kAppInstalledVersion;

  /// Reads the runtime binary version via `PackageInfo.fromPlatform().version`,
  /// falling back to [kAppInstalledVersion] only when running in headless tests.
  Future<String> resolveInstalledVersion() async {
    if (_testInstalledVersionOverride != null) {
      return _testInstalledVersionOverride!;
    }
    if (_cachedInstalledVersion != null) {
      return _cachedInstalledVersion!;
    }
    try {
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        final info = await PackageInfo.fromPlatform();
        final parsed = normalizeVersionString(info.version);
        if (parsed.isNotEmpty && parsed != '0.0.0') {
          _cachedInstalledVersion = parsed;
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[AppSelfUpdateService] PackageInfo fallback: $e');
    }
    return kAppInstalledVersion;
  }

  /// Strips `v`/`V`/`fw-v`, `+build`, and `-prerelease` into clean `major.minor.patch`.
  static String normalizeVersionString(String raw) {
    var s = raw.trim();
    final lower = s.toLowerCase();
    if (lower.startsWith('fw-v')) {
      s = s.substring(4);
    } else if (lower.startsWith('fw-')) {
      s = s.substring(3);
    } else if (lower.startsWith('v')) {
      s = s.substring(1);
    }
    s = s.split('+').first.split('-').first.trim();
    return s;
  }

  /// Parses any version string into `[major, minor, patch]`.
  static List<int> parseSemVer(String raw) {
    final clean = normalizeVersionString(raw);
    final rawParts = clean.split('.');
    return List<int>.generate(3, (i) {
      if (i >= rawParts.length) return 0;
      final digits = RegExp(r'^\d+').firstMatch(rawParts[i].trim())?.group(0);
      return digits != null ? (int.tryParse(digits) ?? 0) : 0;
    });
  }

  /// Returns > 0 if v1 > v2, < 0 if v1 < v2, and 0 if equal.
  static int compareSemVer(String v1, String v2) {
    final parts1 = parseSemVer(v1);
    final parts2 = parseSemVer(v2);
    for (int i = 0; i < 3; i++) {
      if (parts1[i] != parts2[i]) return parts1[i].compareTo(parts2[i]);
    }
    return 0;
  }

  /// Clears stale `pending_update_version` (and obsolete `dismissed_app_update_version`)
  /// on app launch whenever `installedVersion >= cachedVersion`.
  Future<void> clearStaleUpdateStateOnLaunch() async {
    final installed = await resolveInstalledVersion();
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getString(kPendingUpdateVersionKey);
      if (pending != null && compareSemVer(installed, pending) >= 0) {
        await prefs.remove(kPendingUpdateVersionKey);
      }
      final dismissed = prefs.getString(kDismissedUpdateVersionKey);
      if (dismissed != null && compareSemVer(installed, dismissed) >= 0) {
        await prefs.remove(kDismissedUpdateVersionKey);
      }
    } catch (e) {
      debugPrint('[AppSelfUpdateService] SharedPreferences cleanup skipped: $e');
    }
  }

  Future<void> markPendingUpdateVersion(String version) async {
    final clean = normalizeVersionString(version);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kPendingUpdateVersionKey, clean);
    } catch (_) {}
  }

  Future<void> dismissAppUpdateVersion(String version) async {
    final clean = normalizeVersionString(version);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kDismissedUpdateVersionKey, clean);
    } catch (_) {}
  }

  Future<String?> getDismissedUpdateVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(kDismissedUpdateVersionKey);
    } catch (_) {
      return null;
    }
  }

  /// Selects the newest GitHub App Release that:
  /// 1) Is NOT a firmware-only `fw-v*` release,
  /// 2) Has a valid `v*` app version strictly greater than `installedVersion`, and
  /// 3) Contains a matching OS installer asset (`.exe`/`.zip` on Windows, `.apk` on Android) > 1 MB.
  GithubRelease? findLatestValidAppRelease(
    List<GithubRelease> releases, {
    String? installedOverride,
    bool requirePlatformInstaller = true,
    bool? isWindowsOverride,
    bool? isAndroidOverride,
    bool? isLinuxOverride,
    bool? isMacosOverride,
  }) {
    final installed = normalizeVersionString(installedOverride ?? installedVersion);
    final isWin = isWindowsOverride ?? (!kIsWeb && Platform.isWindows);
    final isAnd = isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);
    final isLin = isLinuxOverride ?? (!kIsWeb && Platform.isLinux);
    final isMac = isMacosOverride ?? (!kIsWeb && Platform.isMacOS);

    GithubRelease? best;
    for (final rel in releases) {
      if (rel.isFirmwareOnlyRelease) continue;
      final tagLower = rel.tagName.trim().toLowerCase();
      if (!tagLower.startsWith('v') && RegExp(r'^\d+\.\d+').firstMatch(tagLower) == null) {
        continue;
      }
      if (requirePlatformInstaller &&
          !rel.hasValidPlatformInstaller(
            isWindows: isWin,
            isAndroid: isAnd,
            isLinux: isLin,
            isMacos: isMac,
            minBytes: kMinInstallerBytes,
          )) {
        continue;
      }
      if (compareSemVer(rel.cleanVersion, installed) <= 0) continue;
      if (best == null || compareSemVer(rel.cleanVersion, best.cleanVersion) > 0) {
        best = rel;
      }
    }
    return best;
  }

  /// Fetches GitHub releases, clears stale cached update markers, and updates
  /// [availableUpdateNotifier] ONLY when a strictly newer valid App Release exists.
  Future<GithubRelease?> checkForUpdate({
    bool forceRefresh = true,
    bool respectDismissed = true,
  }) async {
    isCheckingNotifier.value = true;
    try {
      await clearStaleUpdateStateOnLaunch();
      final releases = await GithubReleaseService.instance.fetchReleases(
        forceRefresh: forceRefresh,
      );
      if (releases.isEmpty) {
        availableUpdateNotifier.value = null;
        return null;
      }

      final candidate = findLatestValidAppRelease(
        releases,
        requirePlatformInstaller: !Platform.environment.containsKey('FLUTTER_TEST'),
      );
      if (candidate == null) {
        availableUpdateNotifier.value = null;
        return null;
      }

      if (respectDismissed) {
        final dismissed = await getDismissedUpdateVersion();
        if (dismissed != null && compareSemVer(candidate.cleanVersion, dismissed) <= 0) {
          availableUpdateNotifier.value = null;
          return null;
        }
      }

      availableUpdateNotifier.value = candidate;
      return candidate;
    } finally {
      isCheckingNotifier.value = false;
    }
  }

  /// Determines if [release] is a newer App Release strictly above [installedVersion]
  /// (ignoring `fw-v*` firmware-only releases, and optionally checking installer size > 1 MB).
  bool isAppUpdateAvailable(
    GithubRelease? release, {
    bool requirePlatformInstaller = false,
    bool? isWindowsOverride,
    bool? isAndroidOverride,
    bool? isLinuxOverride,
    bool? isMacosOverride,
  }) {
    if (release == null || release.isFirmwareOnlyRelease) return false;
    if (compareSemVer(release.cleanVersion, installedVersion) <= 0) return false;
    if (requirePlatformInstaller) {
      final isWin = isWindowsOverride ?? (!kIsWeb && Platform.isWindows);
      final isAnd = isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);
      final isLin = isLinuxOverride ?? (!kIsWeb && Platform.isLinux);
      final isMac = isMacosOverride ?? (!kIsWeb && Platform.isMacOS);
      return release.hasValidPlatformInstaller(
        isWindows: isWin,
        isAndroid: isAnd,
        isLinux: isLin,
        isMacos: isMac,
        minBytes: kMinInstallerBytes,
      );
    }
    return true;
  }

  /// Downloads and launches the native app updater (1-Click EXE/ZIP on Windows, 1-Click APK on Android).
  Future<bool> updateApp({
    required GithubRelease release,
    required void Function(double progress, String status) onProgress,
  }) async {
    try {
      await markPendingUpdateVersion(release.cleanVersion);
      if (Platform.isWindows) {
        final winAsset = release.windowsAppAsset ?? release.windowsZipAsset;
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
        if (androidAsset == null || androidAsset.size <= kMinInstallerBytes) {
          onProgress(0.0, 'No valid Android APK (>1 MB) found in GitHub release assets.');
          return false;
        }

        onProgress(0.05, 'Downloading ${androidAsset.name}...');
        final file = await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: androidAsset,
          forceRefresh: true,
          onProgress: (p) => onProgress(p * 0.92, 'Downloading APK: ${(p * 100).toStringAsFixed(0)}%'),
        );

        if (!file.existsSync() || file.lengthSync() < kMinInstallerBytes) {
          onProgress(0.0, 'Downloaded APK is incomplete (<1 MB). Check internet and retry.');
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
      } else if (Platform.isLinux) {
        final linuxAsset = release.linuxAppAsset;
        if (linuxAsset == null) {
          onProgress(0.0, 'No Linux archive found in GitHub release assets.');
          return false;
        }
        onProgress(0.05, 'Downloading ${linuxAsset.name}...');
        final file = await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: linuxAsset,
          forceRefresh: true,
          onProgress: (p) => onProgress(p * 0.94, 'Downloading Linux build: ${(p * 100).toStringAsFixed(0)}%'),
        );
        onProgress(0.98, 'Opening Linux release archive...');
        await OpenFilex.open(file.path);
        onProgress(1.0, 'Downloaded ${linuxAsset.name} (${file.path})!');
        return true;
      } else if (Platform.isMacOS) {
        final macAsset = release.macosAppAsset;
        if (macAsset == null) {
          onProgress(0.0, 'No macOS bundle found in GitHub release assets.');
          return false;
        }
        onProgress(0.05, 'Downloading ${macAsset.name}...');
        final file = await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: macAsset,
          forceRefresh: true,
          onProgress: (p) => onProgress(p * 0.94, 'Downloading macOS build: ${(p * 100).toStringAsFixed(0)}%'),
        );
        onProgress(0.98, 'Opening macOS release archive...');
        await OpenFilex.open(file.path);
        onProgress(1.0, 'Downloaded ${macAsset.name}!');
        return true;
      } else {
        onProgress(0.0, 'Self-update is supported on Windows, Linux, macOS, and Android.');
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

  @visibleForTesting
  void setInstalledVersionForTest(String? version) {
    _testInstalledVersionOverride =
        version != null ? normalizeVersionString(version) : null;
  }
}
