import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

enum Esp32HardwareTarget {
  standard,
  display4Inch,
  display7Inch,
}

extension Esp32HardwareTargetExt on Esp32HardwareTarget {
  String get shortLabel {
    switch (this) {
      case Esp32HardwareTarget.standard:
        return 'Standard ESP32';
      case Esp32HardwareTarget.display4Inch:
        return '4" Touch Display';
      case Esp32HardwareTarget.display7Inch:
        return '7" Touch Display';
    }
  }

  String get pioEnvName {
    switch (this) {
      case Esp32HardwareTarget.standard:
        return 'esp32dev';
      case Esp32HardwareTarget.display4Inch:
        return 'esp32_display_4inch';
      case Esp32HardwareTarget.display7Inch:
        return 'esp32_display_7inch';
    }
  }

  String factoryFileNameFor(String variantSlug) => GithubRelease.variantFactoryFileName(
        variantSlug,
        hardwareTarget: this,
      );

  String otaFileNameFor(String variantSlug) => GithubRelease.variantOtaFileName(
        variantSlug,
        hardwareTarget: this,
      );

  String get factoryFileName => factoryFileNameFor('esp32');

  String get otaFileName => otaFileNameFor('esp32');
}

enum Esp32DisplayProfile {
  auto,
  guition4848S040,
  makerfabs4Inch,
  waveshare43Rgb,
  wt32Sc01Plus,
  spiSt7796,
}

extension Esp32DisplayProfileExt on Esp32DisplayProfile {
  String get slug {
    switch (this) {
      case Esp32DisplayProfile.auto:
        return 'auto';
      case Esp32DisplayProfile.guition4848S040:
        return 'guition_4848s040';
      case Esp32DisplayProfile.makerfabs4Inch:
        return 'makerfabs_4inch';
      case Esp32DisplayProfile.waveshare43Rgb:
        return 'waveshare_43_rgb';
      case Esp32DisplayProfile.wt32Sc01Plus:
        return 'wt32_sc01_plus';
      case Esp32DisplayProfile.spiSt7796:
        return 'spi_st7796';
    }
  }

  String get label {
    switch (this) {
      case Esp32DisplayProfile.auto:
        return 'Auto-Detect (I2C Probe)';
      case Esp32DisplayProfile.guition4848S040:
        return 'Guition ESP32-4848S040 (4" 480x480)';
      case Esp32DisplayProfile.makerfabs4Inch:
        return 'Makerfabs 4.0" S3 Parallel RGB';
      case Esp32DisplayProfile.waveshare43Rgb:
        return 'Waveshare S3 Touch LCD (CH422G)';
      case Esp32DisplayProfile.wt32Sc01Plus:
        return 'WT32-SC01 Plus (8-bit Parallel)';
      case Esp32DisplayProfile.spiSt7796:
        return '4.0" SPI ST7796S + XPT2046';
    }
  }

  String get badge {
    switch (this) {
      case Esp32DisplayProfile.auto:
        return 'AUTO';
      case Esp32DisplayProfile.guition4848S040:
        return '4848S040';
      case Esp32DisplayProfile.makerfabs4Inch:
        return 'RGB-40';
      case Esp32DisplayProfile.waveshare43Rgb:
        return 'CH422G';
      case Esp32DisplayProfile.wt32Sc01Plus:
        return 'WT32+';
      case Esp32DisplayProfile.spiSt7796:
        return 'ST7796';
    }
  }

  static Esp32DisplayProfile fromSlug(String? slug) {
    final s = (slug ?? '').trim().toLowerCase();
    for (final p in Esp32DisplayProfile.values) {
      if (p.slug == s) return p;
    }
    return Esp32DisplayProfile.auto;
  }
}

class GithubReleaseAsset {
  final String name;
  final String browserDownloadUrl;
  final int size;

  const GithubReleaseAsset({
    required this.name,
    required this.browserDownloadUrl,
    required this.size,
  });

  factory GithubReleaseAsset.fromJson(Map<String, dynamic> json) {
    return GithubReleaseAsset(
      name: json['name'] as String? ?? '',
      browserDownloadUrl: json['browser_download_url'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'browser_download_url': browserDownloadUrl,
    'size': size,
  };
}

class GithubRelease {
  final int id;
  final String tagName;
  final String name;
  final String body;
  final DateTime publishedAt;
  final bool isLatest;
  final List<GithubReleaseAsset> assets;

  const GithubRelease({
    required this.id,
    required this.tagName,
    required this.name,
    required this.body,
    required this.publishedAt,
    this.isLatest = false,
    required this.assets,
  });

  String get cleanVersion {
    final trimmed = tagName.trim();
    final lower = trimmed.toLowerCase();
    String stripped = trimmed;
    if (lower.startsWith('fw-v')) {
      stripped = trimmed.substring(4);
    } else if (lower.startsWith('fw-')) {
      stripped = trimmed.substring(3);
    } else if (lower.startsWith('v')) {
      stripped = trimmed.substring(1);
    }
    return stripped.split('+').first.trim();
  }

  /// Firmware-only releases use `fw-v*` (or `fw-*`) tags and never trigger GCS app updates.
  bool get isFirmwareOnlyRelease {
    final lower = tagName.trim().toLowerCase();
    return lower.startsWith('fw-v') || lower.startsWith('fw-');
  }

  /// Returns true when this release carries a valid >1MB desktop/mobile installer
  /// for the active OS (`RivSweep-GCS-*.exe`/`.zip` on Windows, `.apk` on Android,
  /// `.tar.gz`/`.AppImage` on Linux, `macos*.zip`/`.dmg` on macOS).
  bool hasValidPlatformInstaller({
    required bool isWindows,
    required bool isAndroid,
    bool isLinux = false,
    bool isMacos = false,
    int minBytes = 1000000,
  }) {
    if (isFirmwareOnlyRelease) return false;
    if (isWindows) {
      return assets.any((a) {
        final lower = a.name.toLowerCase();
        return (lower.contains('windows') || lower.contains('portable')) &&
            (lower.endsWith('.exe') || lower.endsWith('.zip')) &&
            a.size > minBytes;
      });
    }
    if (isAndroid) {
      return assets.any(
        (a) => a.name.toLowerCase().endsWith('.apk') && a.size > minBytes,
      );
    }
    if (isLinux) {
      return assets.any((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('linux') &&
            (lower.endsWith('.tar.gz') || lower.endsWith('.appimage') || lower.endsWith('.zip')) &&
            a.size > minBytes;
      });
    }
    if (isMacos) {
      return assets.any((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('macos') &&
            (lower.endsWith('.zip') || lower.endsWith('.dmg')) &&
            a.size > minBytes;
      });
    }
    return false;
  }

  static String variantFactoryFileName(
    String variantSlug, {
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) {
    final slug = normalizeVariantSlug(variantSlug);
    final suffix = switch (hardwareTarget) {
      Esp32HardwareTarget.display4Inch => '-4inch',
      Esp32HardwareTarget.display7Inch => '-7inch',
      Esp32HardwareTarget.standard => '',
    };
    return 'rivsweep-$slug$suffix-factory.bin';
  }

  static String variantOtaFileName(
    String variantSlug, {
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) {
    final slug = normalizeVariantSlug(variantSlug);
    final suffix = switch (hardwareTarget) {
      Esp32HardwareTarget.display4Inch => '-4inch',
      Esp32HardwareTarget.display7Inch => '-7inch',
      Esp32HardwareTarget.standard => '',
    };
    return 'rivsweep-$slug$suffix-ota.bin';
  }

  GithubReleaseAsset? get otaAsset => otaAssetForVariant('esp32');

  GithubReleaseAsset? get factoryAsset => factoryAssetForVariant('esp32');

  static String normalizeVariantSlug(String? slug) {
    final lower = (slug ?? 'esp32').trim().toLowerCase();
    if (lower.contains('s3')) return 'esp32s3';
    if (lower.contains('c3')) return 'esp32c3';
    if (lower.contains('s2')) return 'esp32s2';
    if (lower.contains('c6')) return 'esp32c6';
    return 'esp32';
  }

  List<String> _candidateSuffixes(Esp32HardwareTarget target) {
    switch (target) {
      case Esp32HardwareTarget.display4Inch:
        return ['-4inch', ''];
      case Esp32HardwareTarget.display7Inch:
        return ['-7inch', ''];
      case Esp32HardwareTarget.standard:
        return [''];
    }
  }

  /// Resolves the exact OTA asset matching [variantSlug] (`esp32`, `esp32s3`, etc.).
  /// Never silently downgrades e.g. `esp32s3` to `esp32`.
  GithubReleaseAsset? otaAssetForVariant(
    String variantSlug, {
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) {
    final slug = normalizeVariantSlug(variantSlug);
    for (final suffix in _candidateSuffixes(hardwareTarget)) {
      final expected = 'rivsweep-$slug$suffix-ota.bin';
      for (final a in assets) {
        if (a.name.toLowerCase() == expected) return a;
      }
    }
    return null;
  }

  /// Resolves the exact merged 0x0 factory asset matching [variantSlug].
  /// Never silently falls back to another chip family.
  GithubReleaseAsset? factoryAssetForVariant(
    String variantSlug, {
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) {
    final slug = normalizeVariantSlug(variantSlug);
    for (final suffix in _candidateSuffixes(hardwareTarget)) {
      final expected = 'rivsweep-$slug$suffix-factory.bin';
      for (final a in assets) {
        if (a.name.toLowerCase() == expected) return a;
      }
    }
    return null;
  }

  GithubReleaseAsset? otaAssetFor(Esp32HardwareTarget target) {
    final targetName = target.otaFileName;
    try {
      return assets.firstWhere((a) => a.name == targetName);
    } catch (_) {
      return otaAsset;
    }
  }

  GithubReleaseAsset? factoryAssetFor(Esp32HardwareTarget target) {
    final targetName = target.factoryFileName;
    try {
      return assets.firstWhere((a) => a.name == targetName);
    } catch (_) {
      return factoryAsset;
    }
  }

  GithubReleaseAsset? get windowsAppAsset {
    try {
      return assets.firstWhere((a) => a.name.toLowerCase().contains('windows') && a.name.endsWith('.exe'));
    } catch (_) {
      return null;
    }
  }

  GithubReleaseAsset? get androidAppAsset {
    try {
      return assets.firstWhere((a) => a.name.toLowerCase().contains('android') && a.name.endsWith('.apk'));
    } catch (_) {
      return null;
    }
  }

  GithubReleaseAsset? get windowsZipAsset {
    try {
      return assets.firstWhere((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('windows') && lower.endsWith('.zip');
      });
    } catch (_) {
      return null;
    }
  }

  GithubReleaseAsset? get linuxAppAsset {
    try {
      return assets.firstWhere((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('linux') &&
            (lower.endsWith('.tar.gz') || lower.endsWith('.appimage') || lower.endsWith('.zip'));
      });
    } catch (_) {
      return null;
    }
  }

  GithubReleaseAsset? get macosAppAsset {
    try {
      return assets.firstWhere((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('macos') && (lower.endsWith('.zip') || lower.endsWith('.dmg'));
      });
    } catch (_) {
      return null;
    }
  }

  GithubReleaseAsset? get webAppAsset {
    try {
      return assets.firstWhere((a) {
        final lower = a.name.toLowerCase();
        return lower.contains('web') && lower.endsWith('.zip');
      });
    } catch (_) {
      return null;
    }
  }

  factory GithubRelease.fromJson(Map<String, dynamic> json, {bool isLatest = false}) {
    final rawAssets = json['assets'] as List<dynamic>? ?? [];
    return GithubRelease(
      id: (json['id'] as num?)?.toInt() ?? 0,
      tagName: json['tag_name'] as String? ?? 'v1.0.0',
      name: json['name'] as String? ?? (json['tag_name'] as String? ?? 'Release'),
      body: json['body'] as String? ?? '',
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? '') ?? DateTime.now(),
      isLatest: isLatest,
      assets: rawAssets.map((a) => GithubReleaseAsset.fromJson(a as Map<String, dynamic>)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tag_name': tagName,
    'name': name,
    'body': body,
    'published_at': publishedAt.toIso8601String(),
    'is_latest': isLatest,
    'assets': assets.map((a) => a.toJson()).toList(),
  };
}

class GithubReleaseService {
  static const String kGithubOwner = 'KhanTafazzul';
  static const String kGithubRepo = 'rivsweep';
  static const String kReleasesUrl = 'https://api.github.com/repos/$kGithubOwner/$kGithubRepo/releases';
  static const String kLatestReleaseUrl = 'https://api.github.com/repos/$kGithubOwner/$kGithubRepo/releases/latest';

  static final GithubReleaseService instance = GithubReleaseService._internal();
  GithubReleaseService._internal();

  List<GithubRelease> _cachedReleases = [];
  List<GithubRelease> get releases => List.unmodifiable(_cachedReleases);

  @visibleForTesting
  void setReleasesForTest(List<GithubRelease> list) {
    _cachedReleases = List<GithubRelease>.from(list);
  }

  Future<File> _getCacheIndexFile() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'github_releases_cache.json'));
  }

  Future<Directory> _getFirmwareCacheDir(String tagName) async {
    final dir = await getApplicationSupportDirectory();
    final cleanTag = tagName.replaceAll(RegExp(r'[^\w\.\-]'), '_');
    final targetDir = Directory(p.join(dir.path, 'firmware_cache', cleanTag));
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }
    return targetDir;
  }

  /// Fetches all published GitHub releases (newest first).
  /// Falls back to local cached JSON if offline in the field.
  Future<List<GithubRelease>> fetchReleases({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedReleases.isNotEmpty) {
      return _cachedReleases;
    }

    try {
      final res = await http.get(
        Uri.parse(kReleasesUrl),
        headers: {
          'Accept': 'application/vnd.github.v3+json',
          'User-Agent': 'RivSweep-GCS-App',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final List<dynamic> data = jsonDecode(res.body) as List<dynamic>;
        final parsed = <GithubRelease>[];
        for (int i = 0; i < data.length; i++) {
          final item = data[i] as Map<String, dynamic>;
          if (item['draft'] == true) continue;
          parsed.add(GithubRelease.fromJson(item, isLatest: i == 0));
        }

        if (parsed.isNotEmpty) {
          _cachedReleases = parsed;
          final cacheFile = await _getCacheIndexFile();
          await cacheFile.writeAsString(res.body);
          return _cachedReleases;
        }
      }
    } catch (e) {
      debugPrint('[GithubReleaseService] Network fetch error: $e');
    }

    // Offline fallback from local disk cache
    try {
      final cacheFile = await _getCacheIndexFile();
      if (cacheFile.existsSync()) {
        final content = await cacheFile.readAsString();
        final List<dynamic> data = jsonDecode(content) as List<dynamic>;
        final parsed = <GithubRelease>[];
        for (int i = 0; i < data.length; i++) {
          final item = data[i] as Map<String, dynamic>;
          if (item['draft'] == true) continue;
          parsed.add(GithubRelease.fromJson(item, isLatest: i == 0));
        }
        if (parsed.isNotEmpty) {
          _cachedReleases = parsed;
          return _cachedReleases;
        }
      }
    } catch (e) {
      debugPrint('[GithubReleaseService] Cache read error: $e');
    }

    // Default safe fallback if repo hasn't published tags yet or offline without cache
    if (_cachedReleases.isEmpty) {
      _cachedReleases = [
        GithubRelease(
          id: 155,
          tagName: 'v1.5.5',
          name: 'RivSweep v1.5.5 — Optical Liquid Glass & Tablet UX Overhaul',
          body: '''### What's New & Fixed in v1.5.5
- **Real Apple Optical Liquid Glass Shader (`apple_liquid_glass.frag`):** Added live GLSL center dome magnification paired with 3x+ stronger corner/border meniscus refraction and chromatic dispersion across panels, orbs, top bar, and dialogs — zero thick white/blue painted borders.
- **Live Map Pan & Zoom Refraction Tracking:** Synced glass backdrop sampling to live map drag, zoom, rotation, and async tile loads so glass never freezes on stale map coordinates.
- **Single-Window Desktop Launch & Transparent Opening:** Replaced the small 460x300 loading box and second splash screen with a direct centered 1280x760 window and transparent Apple Liquid Glass opening capsule.
- **Unified Theme, Safety & Field Polish:** Bundled offline Inter + JetBrains Mono typography, 3-step connection stepper, strict `No data` offline indicators, sticky Hold-to-Flash bar, and masked operator/Wi-Fi privacy.''',
          publishedAt: DateTime(2026, 12, 16),
          isLatest: true,
          assets: [
            for (final chip in const ['esp32', 'esp32s3', 'esp32c3', 'esp32s2', 'esp32c6']) ...[
              GithubReleaseAsset(
                name: GithubRelease.variantFactoryFileName(chip),
                browserDownloadUrl:
                    'https://github.com/$kGithubOwner/$kGithubRepo/releases/download/v1.5.5/${GithubRelease.variantFactoryFileName(chip)}',
                size: 1085952,
              ),
              GithubReleaseAsset(
                name: GithubRelease.variantOtaFileName(chip),
                browserDownloadUrl:
                    'https://github.com/$kGithubOwner/$kGithubRepo/releases/download/v1.5.5/${GithubRelease.variantOtaFileName(chip)}',
                size: 1020416,
              ),
            ],
            const GithubReleaseAsset(
              name: 'RivSweep-GCS-Windows.exe',
              browserDownloadUrl: 'https://github.com/$kGithubOwner/$kGithubRepo/releases/download/v1.5.5/RivSweep-GCS-Windows.exe',
              size: 25000000,
            ),
            const GithubReleaseAsset(
              name: 'RivSweep-GCS-Android.apk',
              browserDownloadUrl: 'https://github.com/$kGithubOwner/$kGithubRepo/releases/download/v1.5.5/RivSweep-GCS-Android.apk',
              size: 35000000,
            ),
          ],
        )
      ];
    }

    return _cachedReleases;
  }

  /// Checks whether an asset is already downloaded and cached locally on disk.
  Future<bool> isAssetCached(String tagName, String assetName) async {
    final file = await getCachedAssetFile(tagName, assetName);
    return file.existsSync() && file.lengthSync() > 0;
  }

  Future<File> getCachedAssetFile(String tagName, String assetName) async {
    final dir = await _getFirmwareCacheDir(tagName);
    return File(p.join(dir.path, assetName));
  }

  /// Returns all release tags currently cached on local disk under `firmware_cache/`
  /// containing a valid factory image for [variantSlug].
  Future<Set<String>> listCachedTagsForVariant(
    String variantSlug, {
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) async {
    final cachedTags = <String>{};
    try {
      final rootDir = Directory(p.join((await getApplicationSupportDirectory()).path, 'firmware_cache'));
      if (!rootDir.existsSync()) return cachedTags;
      final slug = GithubRelease.normalizeVariantSlug(variantSlug);
      final suffixes = switch (hardwareTarget) {
        Esp32HardwareTarget.display4Inch => ['-4inch', ''],
        Esp32HardwareTarget.display7Inch => ['-7inch', ''],
        Esp32HardwareTarget.standard => [''],
      };
      for (final tagDir in rootDir.listSync().whereType<Directory>()) {
        final tagName = p.basename(tagDir.path);
        for (final suffix in suffixes) {
          final candidate = File(p.join(tagDir.path, 'rivsweep-$slug$suffix-factory.bin'));
          if (candidate.existsSync() && candidate.lengthSync() > 100000) {
            cachedTags.add(tagName);
            break;
          }
        }
      }
    } catch (_) {}
    return cachedTags;
  }

  /// Finds any cached factory binary matching [variantSlug] under [tagName] or any offline tag.
  Future<File?> findCachedFactoryForVariant(
    String variantSlug, {
    String? preferredTagName,
    Esp32HardwareTarget hardwareTarget = Esp32HardwareTarget.standard,
  }) async {
    final slug = GithubRelease.normalizeVariantSlug(variantSlug);
    final suffixes = switch (hardwareTarget) {
      Esp32HardwareTarget.display4Inch => ['-4inch', ''],
      Esp32HardwareTarget.display7Inch => ['-7inch', ''],
      Esp32HardwareTarget.standard => [''],
    };

    if (preferredTagName != null && preferredTagName.isNotEmpty) {
      for (final suffix in suffixes) {
        final f = await getCachedAssetFile(preferredTagName, 'rivsweep-$slug$suffix-factory.bin');
        if (f.existsSync() && f.lengthSync() > 100000) return f;
      }
    }

    try {
      final rootDir = Directory(p.join((await getApplicationSupportDirectory()).path, 'firmware_cache'));
      if (!rootDir.existsSync()) return null;
      final dirs = rootDir.listSync().whereType<Directory>().toList()
        ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      for (final tagDir in dirs) {
        for (final suffix in suffixes) {
          final candidate = File(p.join(tagDir.path, 'rivsweep-$slug$suffix-factory.bin'));
          if (candidate.existsSync() && candidate.lengthSync() > 100000) {
            return candidate;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Downloads an asset from GitHub with stream progress (0.0 to 1.0) and caches it.
  Future<File> downloadAsset({
    required String tagName,
    required GithubReleaseAsset asset,
    void Function(double progress)? onProgress,
    bool forceRefresh = false,
  }) async {
    final targetFile = await getCachedAssetFile(tagName, asset.name);
    if (!forceRefresh && targetFile.existsSync() && targetFile.lengthSync() > 0) {
      onProgress?.call(1.0);
      return targetFile;
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(asset.browserDownloadUrl));
      request.headers['User-Agent'] = 'RivSweep-GCS-App';
      final response = await client.send(request);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final contentLength = response.contentLength ?? asset.size;
        int received = 0;
        final sink = targetFile.openWrite();

        await response.stream.listen(
          (chunk) {
            received += chunk.length;
            sink.add(chunk);
            if (contentLength > 0) {
              final prog = (received / contentLength).clamp(0.0, 1.0);
              onProgress?.call(prog);
            }
          },
          onDone: () async {
            await sink.flush();
            await sink.close();
          },
          onError: (e) {
            sink.close();
            if (targetFile.existsSync()) targetFile.deleteSync();
            throw e;
          },
          cancelOnError: true,
        ).asFuture();

        onProgress?.call(1.0);
        return targetFile;
      } else {
        throw Exception('Download failed with HTTP ${response.statusCode}');
      }
    } finally {
      client.close();
    }
  }
}
