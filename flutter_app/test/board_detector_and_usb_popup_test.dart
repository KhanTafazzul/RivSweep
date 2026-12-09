import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/esp_firmware_center_page.dart';
import 'package:river_boat_controller/screens/home_screen.dart';
import 'package:river_boat_controller/services/app_self_update_service.dart';
import 'package:river_boat_controller/services/board_detector_service.dart';
import 'package:river_boat_controller/services/database_service.dart';
import 'package:river_boat_controller/services/github_release_service.dart';
import 'package:river_boat_controller/services/usb_flash_service.dart';
import 'package:river_boat_controller/widgets/usb_esp32_slide_popup.dart';

void main() {
  tearDown(() {
    AppSelfUpdateService.instance.setAvailableUpdateForTest(null);
    BoardDetectorService.instance.clearForTest();
    UsbFlashService.instance.activePortNotifier.value = null;
  });

  group('BoardDetectorService esptool flash-id parsing', () {
    test('parses classic ESP32-D0WD-V3 with 4MB flash and MAC', () {
      const sample = '''
esptool v5.4.0
Serial port COM4
Connecting....
Detecting chip type... ESP32
Chip is ESP32-D0WD-V3 (revision v3.1)
Features: WiFi, BT, Dual Core, 240MHz
Crystal is 40MHz
MAC: 24:6f:28:11:22:33
Stub running...
Detected flash size: 4MB
Hard resetting via RTS pin...
''';
      final parsed = BoardDetectorService.parseEsptoolFlashIdOutput(
        sample,
        port: 'COM4',
        friendlyName: 'Silicon Labs CP210x USB to UART Bridge (COM4)',
      );
      expect(parsed, isNotNull);
      expect(parsed!.chipVariantSlug, 'esp32');
      expect(parsed.displayModelLabel, 'ESP32');
      expect(parsed.revision, 'v3.1');
      expect(parsed.flashSizeMb, 4);
      expect(parsed.macAddress, '24:6f:28:11:22:33');
      expect(parsed.fullProfileLabel, 'ESP32 (Rev v3.1 • 4MB Flash) • COM4');
    });

    test('parses ESP32-S3 (QFN56) (revision v0.2) with 8MB flash', () {
      const sample = '''
esptool v5.4.0
Serial port COM5
Connecting...
Chip is ESP32-S3 (QFN56) (revision v0.2)
Features: WiFi, BLE, Embedded PSRAM 8MB
MAC: DC:54:75:AA:BB:CC
Detected flash size: 8MB
''';
      final parsed = BoardDetectorService.parseEsptoolFlashIdOutput(
        sample,
        port: 'COM5',
        pnpDeviceId: r'USB\VID_303A&PID_1001\DC5475AABBCC',
      );
      expect(parsed, isNotNull);
      expect(parsed!.chipVariantSlug, 'esp32s3');
      expect(parsed.displayModelLabel, 'ESP32-S3');
      expect(parsed.revision, 'v0.2');
      expect(parsed.flashSizeMb, 8);
      expect(parsed.macAddress, 'dc:54:75:aa:bb:cc');
      expect(parsed.fullProfileLabel, 'ESP32-S3 (Rev v0.2 • 8MB Flash) • COM5');
      expect(parsed.compactBadgeLabel, 'ESP32-S3 • 8MB • COM5');
    });

    test('parses ESP32-C3 (QFN32) (revision v0.4) with 4MB flash', () {
      const sample = '''
esptool v5.4.0
Serial port COM7
Chip is ESP32-C3 (QFN32) (revision v0.4)
MAC: 60:55:f9:12:34:56
Detected flash size: 4MB
''';
      final parsed = BoardDetectorService.parseEsptoolFlashIdOutput(sample, port: 'COM7');
      expect(parsed, isNotNull);
      expect(parsed!.chipVariantSlug, 'esp32c3');
      expect(parsed.displayModelLabel, 'ESP32-C3');
      expect(parsed.revision, 'v0.4');
      expect(parsed.flashSizeMb, 4);
    });
  });

  group('Variant binary matching & blocking', () {
    test('blocks flashing cleanly when release lacks detected variant binary', () async {
      final esp32OnlyRelease = GithubRelease(
        id: 2,
        tagName: 'v1.2.0',
        name: 'v1.2.0',
        body: 'ESP32 release',
        publishedAt: DateTime(2026, 12, 4),
        isLatest: true,
        assets: const [
          GithubReleaseAsset(
            name: 'rivsweep-esp32-factory.bin',
            browserDownloadUrl: 'https://example.com/rivsweep-esp32-factory.bin',
            size: 1024000,
          ),
        ],
      );

      expect(esp32OnlyRelease.factoryAssetForVariant('esp32'), isNotNull);
      expect(esp32OnlyRelease.factoryAssetForVariant('esp32s3'), isNull);

      final missingMsg = await UsbFlashService.instance.validateVariantBinaryAvailability(
        release: esp32OnlyRelease,
        variantSlug: 'esp32s3',
        variantLabel: 'ESP32-S3',
      );
      expect(
        missingMsg,
        'No firmware build found for ESP32-S3 in this release. Select a release that includes esp32s3.',
      );
      expect(
        UsbFlashService.parseActualChipSlugFromError([
          'ERROR: A fatal error occurred: This chip is ESP32-S3, not ESP32. Wrong chip argument?',
        ]),
        'esp32s3',
      );
    });
  });

  group('UsbEsp32SlidePopup & EspFirmwareCenterPage Liquid Glass UI', () {
    Widget wrapWithOverlay(
      Widget child, {
      required Size size,
      Future<UsbFlashResult> Function({
        required String port,
        required GithubRelease release,
        required String variantSlug,
        required String variantLabel,
        required bool preferOfflineCacheOnly,
      })? flashRunner,
    }) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BoatProvider()),
          ChangeNotifierProvider(create: (_) => MissionProvider()),
        ],
        child: MaterialApp(
          builder: (context, inner) => MediaQuery(
            data: MediaQueryData(size: size),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (inner != null) inner,
                Overlay(
                  initialEntries: [
                    OverlayEntry(
                      builder: (_) => UsbEsp32SlidePopup(flashRunnerForTest: flashRunner),
                    ),
                  ],
                ),
              ],
            ),
          ),
          home: child,
        ),
      );
    }

    for (final viewport in <({String name, Size size})>[
      (name: '1440x900 Desktop', size: const Size(1440, 900)),
      (name: '800x750 Tablet', size: const Size(800, 750)),
      (name: '390x844 Phone', size: const Size(390, 844)),
    ]) {
      testWidgets('slides in on left with all 3 buttons cleanly at ${viewport.name}', (tester) async {
        tester.view.physicalSize = viewport.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        String? capturedSlug;
        await tester.pumpWidget(
          wrapWithOverlay(
            const HomeScreen(),
            size: viewport.size,
            flashRunner: ({
              required port,
              required release,
              required variantSlug,
              required variantLabel,
              required preferOfflineCacheOnly,
            }) async {
              capturedSlug = variantSlug;
              return const UsbFlashResult(success: true, logs: ['Flashed OK']);
            },
          ),
        );
        await tester.pump();

        const port = UsbComPort(
          port: 'COM5',
          friendlyName: 'USB Serial Device (COM5)',
          pnpDeviceId: r'USB\VID_303A&PID_1001\123',
          isNativeEspUsb: true,
        );
        UsbFlashService.instance.activePortNotifier.value = port;
        BoardDetectorService.instance.injectDetectedBoardForTest(
          const DetectedEspBoard(
            comPort: 'COM5',
            friendlyName: 'USB Serial Device (COM5)',
            chipFamilyRaw: 'ESP32-S3 (QFN56) (revision v0.2)',
            chipVariantSlug: 'esp32s3',
            displayModelLabel: 'ESP32-S3',
            revision: 'v0.2',
            flashSizeMb: 8,
            macAddress: 'dc:54:75:aa:bb:cc',
            isProbedFromEsptool: true,
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 380));

        expect(find.text('ESP32 CONNECTED ON COM5'), findsOneWidget);
        expect(find.text('ESP32-S3 • 8MB • COM5'), findsOneWidget);
        expect(find.text('ESP32-S3 (Auto-Detected)'), findsOneWidget);
        expect(find.text('UPDATE FIRMWARE'), findsOneWidget);
        expect(find.text('REINSTALL'), findsOneWidget);
        expect(find.text('USE OLDER CODE (ROLLBACK)'), findsOneWidget);

        // Positioned on left-hand edge (x <= 80)
        final popupTopLeft = tester.getTopLeft(find.text('ESP32 CONNECTED ON COM5'));
        expect(popupTopLeft.dx, lessThan(80));

        // Tapping REINSTALL invokes variant-exact slug and auto-dismisses after confirmation
        await tester.tap(find.text('REINSTALL'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump();
        expect(capturedSlug, 'esp32s3');
        expect(find.text('CONNECTED TO RIVSWEEP-01'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 1300));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('CONNECTED TO RIVSWEEP-01'), findsNothing);
      });
    }

    testWidgets('manual chip override + rollback + retry on flash failure unlock UI without restart', (tester) async {
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      int attemptCount = 0;
      final List<String> slugsCalled = [];
      final List<String> tagsCalled = [];

      await tester.pumpWidget(
        wrapWithOverlay(
          const HomeScreen(),
          size: const Size(1280, 840),
          flashRunner: ({
            required port,
            required release,
            required variantSlug,
            required variantLabel,
            required preferOfflineCacheOnly,
          }) async {
            attemptCount++;
            slugsCalled.add(variantSlug);
            tagsCalled.add(release.tagName);
            if (attemptCount == 1) {
              return const UsbFlashResult(
                success: false,
                errorBanner: 'Hold the BOOT button on the ESP32 and click Retry Flash.',
                logs: ['Connecting........_____.....', 'Timed out waiting for packet header'],
              );
            }
            return const UsbFlashResult(success: true, logs: ['Hash of data verified.']);
          },
        ),
      );
      await tester.pump();

      const port = UsbComPort(
        port: 'COM5',
        friendlyName: 'USB-SERIAL CH340 (COM5)',
        pnpDeviceId: r'USB\VID_1A86&PID_7523\456',
      );
      UsbFlashService.instance.activePortNotifier.value = port;
      BoardDetectorService.instance.injectDetectedBoardForTest(
        const DetectedEspBoard(
          comPort: 'COM5',
          friendlyName: 'USB-SERIAL CH340 (COM5)',
          chipFamilyRaw: 'ESP32',
          chipVariantSlug: 'esp32',
          displayModelLabel: 'ESP32',
          isProbedFromEsptool: false,
        ),
        probeError: 'Could not read flash-id on COM5.',
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      expect(find.text('Auto-Detect Failed — Select Chip'), findsOneWidget);

      // Select ESP32-C3 manually from inline glass dropdown
      await tester.tap(find.text('Auto-Detect Failed — Select Chip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('ESP32-C3'), findsOneWidget);
      await tester.tap(find.text('ESP32-C3'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(BoardDetectorService.instance.effectiveChipSlug, 'esp32c3');

      // Expand rollback list and select an older version (or trigger flash & hit failure first)
      await tester.tap(find.text('UPDATE FIRMWARE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Attempt 1 failed -> inline error banner + RETRY FLASH + BACK visible, UI unlocked!
      expect(attemptCount, 1);
      expect(slugsCalled, ['esp32c3']);
      expect(find.text('RETRY FLASH'), findsOneWidget);
      expect(find.text('BACK'), findsOneWidget);
      expect(
        find.text('Hold the BOOT button on the ESP32 and click Retry Flash.'),
        findsOneWidget,
      );

      // Retry directly in-place without restarting the app
      await tester.tap(find.text('RETRY FLASH'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(attemptCount, 2);
      expect(slugsCalled, ['esp32c3', 'esp32c3']);
      expect(find.text('CONNECTED TO RIVSWEEP-01'), findsOneWidget);

      // Let auto-dismiss finish so no pending timers remain
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('EspFirmwareCenterPage Card 1 & Card 3 sync with BoardDetectorService variant', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await DatabaseService.instance.saveSetting('has_wired_flashed_esp32', 'false');

      UsbFlashService.instance.activePortNotifier.value = const UsbComPort(
        port: 'COM5',
        friendlyName: 'USB Serial Device (COM5)',
        isNativeEspUsb: true,
      );
      BoardDetectorService.instance.injectDetectedBoardForTest(
        const DetectedEspBoard(
          comPort: 'COM5',
          chipFamilyRaw: 'ESP32-S3 (QFN56) (revision v0.2)',
          chipVariantSlug: 'esp32s3',
          displayModelLabel: 'ESP32-S3',
          revision: 'v0.2',
          flashSizeMb: 8,
          isProbedFromEsptool: true,
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => BoatProvider()),
            ChangeNotifierProvider(create: (_) => MissionProvider()),
          ],
          child: const MaterialApp(
            home: EspFirmwareCenterPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('ESP32-S3 (Rev v0.2 • 8MB Flash) • COM5 • USB'), findsOneWidget);
      expect(find.text('ESP32-S3 (Auto-Detected)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('First-time upload requires USB wire'),
        120.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('First-time upload requires USB wire'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('HOLD TO FLASH'),
        120.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('HOLD TO FLASH'), findsOneWidget);
      expect(find.textContaining('(ESP32-S3)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Check for App Updates'),
        150.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Check for App Updates'), findsOneWidget);
    });

    testWidgets('Mobile HUD shows live UPDATE pill and opens AppUpdateDialog on tap', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      AppSelfUpdateService.instance.setAvailableUpdateForTest(
        GithubRelease(
          id: 99,
          tagName: 'v1.4.0',
          name: 'RivSweep v1.4.0',
          body: 'Test update',
          publishedAt: DateTime(2026, 12, 4),
          isLatest: true,
          assets: const [
            GithubReleaseAsset(
              name: 'RivSweep-GCS-Android.apk',
              browserDownloadUrl: 'https://example.com/RivSweep-GCS-Android.apk',
              size: 35000000,
            ),
          ],
        ),
      );

      await tester.pumpWidget(wrapWithOverlay(const HomeScreen(), size: const Size(390, 844)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('UPDATE v1.4.0'), findsOneWidget);
      await tester.tap(find.text('UPDATE v1.4.0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.text('APP UPDATE AVAILABLE'), findsOneWidget);
    });
  });
}
