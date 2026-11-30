import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:river_boat_controller/models/telemetry.dart';
import 'package:river_boat_controller/services/app_self_update_service.dart';
import 'package:river_boat_controller/services/github_release_service.dart';
import 'package:river_boat_controller/widgets/app_update_dialog.dart';

void main() {
  group('GithubRelease & Assets Model', () {
    test('Parses GitHub release JSON and resolves standardized asset names', () {
      final json = {
        'id': 101,
        'tag_name': 'v1.2.0',
        'name': 'Release 1.2.0',
        'body': 'Added dual-bank OTA receiver and new sweep routes.',
        'published_at': '2026-11-30T10:00:00Z',
        'assets': [
          {
            'name': 'rivsweep-esp32-factory.bin',
            'browser_download_url': 'https://example.com/factory.bin',
            'size': 1085952,
          },
          {
            'name': 'rivsweep-esp32-ota.bin',
            'browser_download_url': 'https://example.com/ota.bin',
            'size': 1020416,
          },
          {
            'name': 'RivSweep-GCS-Windows-Portable-x64.zip',
            'browser_download_url': 'https://example.com/windows.zip',
            'size': 25000000,
          },
          {
            'name': 'RivSweep-GCS-Windows.exe',
            'browser_download_url': 'https://example.com/windows.exe',
            'size': 20000000,
          },
          {
            'name': 'RivSweep-GCS-Android.apk',
            'browser_download_url': 'https://example.com/android.apk',
            'size': 30000000,
          },
        ]
      };

      final release = GithubRelease.fromJson(json, isLatest: true);

      expect(release.cleanVersion, equals('1.2.0'));
      expect(release.isLatest, isTrue);
      expect(release.factoryAsset, isNotNull);
      expect(release.factoryAsset!.name, equals('rivsweep-esp32-factory.bin'));
      expect(release.otaAsset, isNotNull);
      expect(release.otaAsset!.name, equals('rivsweep-esp32-ota.bin'));
      expect(release.windowsAppAsset, isNotNull);
      expect(release.windowsZipAsset, isNotNull);
      expect(release.windowsZipAsset!.name, equals('RivSweep-GCS-Windows-Portable-x64.zip'));
      expect(release.androidAppAsset, isNotNull);
    });
  });

  group('AppSelfUpdateService - Version Comparison', () {
    test('Detects available update when remote tag is higher than installed', () {
      final releaseNewer = GithubRelease(
        id: 1,
        tagName: 'v1.3.0',
        name: 'v1.3.0',
        body: '',
        publishedAt: DateTime.now(),
        assets: [],
      );

      final releaseCurrent = GithubRelease(
        id: 2,
        tagName: 'v1.2.0',
        name: 'v1.2.0',
        body: '',
        publishedAt: DateTime.now(),
        assets: [],
      );

      expect(AppSelfUpdateService.instance.isAppUpdateAvailable(releaseNewer), isTrue);
      expect(AppSelfUpdateService.instance.isAppUpdateAvailable(releaseCurrent), isFalse);
      expect(AppSelfUpdateService.instance.isAppUpdateAvailable(null), isFalse);
    });
  });

  group('TelemetryData - Firmware Version Support', () {
    test('Correctly serializes and deserializes fw_ver field', () {
      final initial = TelemetryData.initial();
      expect(initial.fwVer, equals('1.0.0'));

      final json = initial.toJson();
      expect(json['fw_ver'], equals('1.0.0'));

      json['fw_ver'] = '1.2.5';
      final parsed = TelemetryData.fromJson(json);
      expect(parsed.fwVer, equals('1.2.5'));

      final copied = parsed.copyWith(fwVer: '2.0.0');
      expect(copied.fwVer, equals('2.0.0'));
    });
  });

  group('AppUpdateDialog - All Format Presentation Widget Test', () {
    testWidgets('Renders all package formats and release notes cleanly', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final release = GithubRelease(
        id: 999,
        tagName: 'v1.3.0',
        name: 'RivSweep Release v1.3.0',
        body: '• Added automatic update detection in all formats.\n• Enhanced RTH curved routing.',
        publishedAt: DateTime.now(),
        assets: [
          GithubReleaseAsset(
            name: 'RivSweep-GCS-Android.apk',
            browserDownloadUrl: 'https://example.com/RivSweep-GCS-Android.apk',
            size: 35000000,
          ),
          GithubReleaseAsset(
            name: 'RivSweep-GCS-Windows-Portable-x64.zip',
            browserDownloadUrl: 'https://example.com/RivSweep-GCS-Windows-Portable-x64.zip',
            size: 25000000,
          ),
          GithubReleaseAsset(
            name: 'RivSweep-GCS-Windows.exe',
            browserDownloadUrl: 'https://example.com/RivSweep-GCS-Windows.exe',
            size: 20000000,
          ),
          GithubReleaseAsset(
            name: 'rivsweep-esp32-ota.bin',
            browserDownloadUrl: 'https://example.com/rivsweep-esp32-ota.bin',
            size: 1050000,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppUpdateDialog(release: release),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify header texts
      expect(find.text('APP UPDATE AVAILABLE'), findsOneWidget);
      expect(find.textContaining('v1.3.0'), findsWidgets);

      // Verify all format tiles
      expect(find.text('Android Phone & Tablet'), findsOneWidget);
      expect(find.text('RivSweep-GCS-Android.apk'), findsOneWidget);

      expect(find.text('Windows Portable 64-bit'), findsOneWidget);
      expect(find.text('RivSweep-GCS-Windows-Portable-x64.zip'), findsOneWidget);

      expect(find.text('Windows Desktop Runner'), findsOneWidget);
      expect(find.text('RivSweep-GCS-Windows.exe'), findsOneWidget);

      expect(find.text('ESP32 Microcontroller Firmware'), findsOneWidget);
      expect(find.text('rivsweep-esp32-ota.bin'), findsOneWidget);

      // Verify action buttons
      expect(find.text('Remind Me Later'), findsOneWidget);
    });
  });
}
