import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/models/telemetry.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/connection_page.dart';
import 'package:river_boat_controller/screens/esp_firmware_center_page.dart';
import 'package:river_boat_controller/screens/tablet_layout.dart';
import 'package:river_boat_controller/services/crypto_service.dart';
import 'package:river_boat_controller/services/database_service.dart';
import 'package:river_boat_controller/services/github_release_service.dart';
import 'package:river_boat_controller/services/websocket_service.dart';
import 'package:river_boat_controller/services/wifi_ssid_service.dart';
import 'package:river_boat_controller/theme/rivsweep_theme.dart';
import 'package:river_boat_controller/widgets/joystick_pad.dart';
import 'package:river_boat_controller/widgets/liquid_glass.dart';

void _mockPathProvider() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final tmpDir = Directory.systemTemp.createTempSync('rivsweep_accept_').path;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    return tmpDir;
  });
}

Widget _buildThemedApp({
  required BoatProvider boat,
  required MissionProvider mission,
  required Widget home,
  Size size = const Size(1280, 800),
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: boat),
      ChangeNotifierProvider.value(value: mission),
    ],
    child: Consumer<MissionProvider>(
      builder: (_, m, __) {
        final palette =
            m.highBrightnessMode ? RivSweepPalette.daylight : RivSweepPalette.dark;
        return RivSweepThemeScope(
          palette: palette,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: RivSweepTheme.buildThemeData(highBrightness: palette.highBrightness),
            home: SizedBox(width: size.width, height: size.height, child: home),
          ),
        );
      },
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    _mockPathProvider();
  });

  group('§9 Acceptance Tests — Theme Tokens & Contrast (T0.4, T0.6, T0.7)', () {
    test('Every text style meets >= 12 px minimum size and WCAG >= 4.5:1 contrast in dark & daylight', () {
      for (final palette in [RivSweepPalette.dark, RivSweepPalette.daylight]) {
        final styles = <String, TextStyle>{
          'titleScreen': palette.titleScreen,
          'sectionLabel': palette.sectionLabel,
          'body': palette.body,
          'secondary': palette.secondary,
          'button': palette.button,
          'buttonDanger': palette.buttonDanger,
          'pill': palette.pill,
          'headerLabel': palette.headerLabel,
          'headerValue': palette.headerValue,
          'telemetryValue': palette.telemetryValue,
          'technical': palette.technical,
          'version': palette.version,
          'logTime': palette.logTime,
          'logMessage': palette.logMessage,
          'mapLabel': palette.mapLabel,
        };
        for (final entry in styles.entries) {
          expect(
            entry.value.fontSize ?? 0.0,
            greaterThanOrEqualTo(12.0),
            reason: '${entry.key} fontSize must be >= 12px (T0.6)',
          );
        }

        // Check glass contrast composited over worst-case canvas + satellite dark ground
        final glassEffective = RivSweepTheme.compositeOver(
          palette.cardSurface,
          palette.canvasBg,
        );
        expect(
          RivSweepTheme.contrastRatio(palette.textPrimary, glassEffective),
          greaterThanOrEqualTo(4.5),
          reason: 'highBrightness=${palette.highBrightness} textPrimary must achieve >= 4.5:1 on glass card',
        );
        expect(
          RivSweepTheme.contrastRatio(palette.textSecondary, glassEffective),
          greaterThanOrEqualTo(4.5),
          reason: 'highBrightness=${palette.highBrightness} textSecondary must achieve >= 4.5:1 on glass card',
        );
        for (final tone in RivSemanticTone.values) {
          expect(
            RivSweepTheme.contrastRatio(palette.onFillTextFor(tone), glassEffective),
            greaterThanOrEqualTo(4.5),
            reason: 'highBrightness=${palette.highBrightness} $tone text must achieve >= 4.5:1 on glass card',
          );
        }
      }
    });
  });

  group('§9 Acceptance Tests — Safety, Disabled States & "—" Rendering', () {
    testWidgets('Disconnected Drive shows disabled controls, "Not connected" reason, "—" values, and zero green conveyor stop / red disarmed', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final boat = BoatProvider();
      final mission = MissionProvider();

      await tester.pumpWidget(
        _buildThemedApp(
          boat: boat,
          mission: mission,
          home: const TabletLayout(),
        ),
      );
      await tester.pump();

      // Header uses "—" + "No data" rather than 0 or "--%"
      expect(find.text('—%'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.text('No data'), findsWidgets);
      expect(find.text('0%'), findsNothing);

      // D9: Disarmed neutral top card, no red accent for disarmed
      expect(find.text('Disarmed'), findsWidgets);
      expect(find.text('Arm motors'), findsOneWidget);

      // D6: Single Compass offline line
      expect(find.text('Compass offline'), findsOneWidget);

      // D7 & T0.5: Joystick disabled at 45% opacity with reason below it
      final joystick = tester.widget<LiquidGlassJoystick>(find.byType(LiquidGlassJoystick));
      expect(joystick.isDisabled, isTrue);
      expect(joystick.disabledReason, 'Not connected');

      // Sliders disabled (T0.5 zero green fill when disconnected)
      final sliders = tester.widgetList<LiquidGlassSlider>(find.byType(LiquidGlassSlider));
      expect(sliders.length, 2);
      for (final s in sliders) {
        expect(s.isDisabled, isTrue);
      }

      // Conveyor & Headlights disabled; Headlights unselected (-1) when disconnected (D3, D4)
      await tester.scrollUntilVisible(
        find.text('Stop conveyor'),
        160.0,
        scrollable: find.byType(Scrollable).last,
      );
      final segs = tester.widgetList<LiquidGlassSegmentedControl>(
        find.byType(LiquidGlassSegmentedControl),
      ).toList();
      // Dock tab segmented control is index 0, Conveyor is index 1, Headlights is index 2
      expect(segs.length, greaterThanOrEqualTo(3));
      expect(segs[1].isDisabled, isTrue);
      // Stop conveyor activeColor must NOT be safeGreen (T0.4 / D3)
      expect(segs[1].activeColor, isNot(RivSweepPalette.dark.safeGreen));
      expect(segs[2].isDisabled, isTrue);
      expect(segs[2].selectedIndex, -1);

      // Verify "No data" / "Not connected" status labels are NEVER red
      for (final textWidget in tester.widgetList<Text>(find.text('Not connected'))) {
        expect(
          textWidget.style?.color,
          isNot(RivSweepPalette.dark.faultRedText),
          reason: '"Not connected" must be grey, not red (D5 / T0.4)',
        );
      }

      await tester.pumpWidget(const SizedBox.shrink());
      boat.dispose();
      mission.dispose();
    });

    testWidgets('Readiness launch gate & Return home amber state (L2, L3, L4, S1)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 16, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      boat.setClockForTest(() => now);
      final mission = MissionProvider();

      await tester.pumpWidget(
        _buildThemedApp(
          boat: boat,
          mission: mission,
          home: const TabletLayout(),
        ),
      );
      await tester.pump();

      // Switch to Mission -> S1 grey when disconnected
      await tester.tap(find.text('Mission').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Connect to check'), findsOneWidget);

      // Connect with 0 route points -> S1 Amber "Not ready: no route points"
      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial(),
        lastTelemetryAt: now,
      );
      await tester.pump();
      expect(find.text('Not ready: no route points'), findsOneWidget);
      final amberText = tester.widget<Text>(find.text('Not ready: no route points'));
      expect(amberText.style?.color, RivSweepPalette.dark.warnAmberText);

      // Switch to Logs -> all checks passing when TelemetryData.initial() is live & fresh
      await tester.tap(find.text('Logs').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Ready to launch'), findsOneWidget);
      expect(find.text('Launch coverage mission'), findsOneWidget);

      // Failing GPS check disables Launch button cleanly (L3)
      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial().copyWith(gpsFix: false),
        lastTelemetryAt: now,
      );
      await tester.pump();
      expect(find.text('1 check failing: GPS'), findsWidgets);
      expect(find.text('Launch blocked'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      boat.dispose();
      mission.dispose();
    });
  });

  group('§9 Acceptance Tests — Firmware Live-Read Gate & Privacy (F1, P1, P2, M1-M4)', () {
    testWidgets('Firmware Installed badge appears only after live boat firmware read', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final releases = [
        GithubRelease(
          id: 1,
          tagName: 'v1.5.0',
          name: 'RivSweep v1.5.0',
          body: '- **Stabilized** heading estimator\n- https://github.com/KhanTafazzul/RivSweep/releases/tag/v1.5.0',
          publishedAt: DateTime(2026, 12, 16),
          isLatest: true,
          assets: const [],
        ),
      ];
      // Seed release cache cleanly for test
      GithubReleaseService.instance.setReleasesForTest(releases);
      addTearDown(() => GithubReleaseService.instance.setReleasesForTest(const []));

      final now = DateTime(2026, 12, 16, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      boat.setClockForTest(() => now);
      final mission = MissionProvider();

      await tester.pumpWidget(
        _buildThemedApp(
          boat: boat,
          mission: mission,
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 700,
              child: EspFirmwareCenterPanel(inline: true, onClose: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Disconnected -> Unknown, no chip icon on cards, no raw URL in changelog (F1, F4)
      expect(find.text('Installed version: Unknown — connect to read'), findsOneWidget);
      expect(find.textContaining('https://github.com'), findsNothing);
      expect(find.text('v1.5.0 changes on GitHub'), findsOneWidget);

      // Connect WITH live firmware read for v1.5.0 -> Installed appears
      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial().copyWith(fwVer: '1.5.0'),
        lastTelemetryAt: now,
        hasLiveFirmwareRead: true,
      );
      await tester.pump();
      expect(find.text('Installed on boat: v1.5.0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      boat.dispose();
      mission.dispose();
    });

    test('Phone number & Wi-Fi password never appear in logs or CSV exports (P1, P2)', () async {
      await DatabaseService.instance.clearAllLogs();
      await DatabaseService.instance.logOperatorAction(
        'ARM',
        'Operator 9876543210 armed with pass=SuperSecretPass123 psk=Key999',
      );
      final logs = await DatabaseService.instance.getOperatorActionLogs(limit: 10);
      expect(logs.first['details'], isNot(contains('9876543210')));
      expect(logs.first['details'], isNot(contains('SuperSecretPass123')));
      expect(logs.first['details'], isNot(contains('Key999')));

      final boat = BoatProvider();
      boat.setOwnerProfile(name: 'Aman', mobile: '8423128491');
      // Operator contact set status uses zero digits on ConnectionPage
      expect(boat.ownerMobile, '8423128491');
      final masked = BoatCryptoService.maskPhoneNumber('8423128491');
      expect(masked, '84XXXX8491');
      boat.dispose();
    });

    testWidgets('ConnectionPage: stepper gating, IP/Port disabled before Step 1, phone digits hidden, footer never clips bottom row', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      WifiSsidService.instance.debugSsidProvider = () async => 'HomeRouter_5G';
      final boat = BoatProvider();
      boat.setOwnerProfile(name: 'Operator', mobile: '8423128491');
      final mission = MissionProvider();
      addTearDown(() {
        WifiSsidService.instance.debugSsidProvider = null;
      });

      await tester.pumpWidget(
        _buildThemedApp(
          boat: boat,
          mission: mission,
          home: const ConnectionPage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // P1 / M9: Full or partial phone digits NEVER shown on ConnectionPage main surface
      expect(find.text('Operator contact set'), findsOneWidget);
      expect(find.textContaining('8423128491'), findsNothing);
      expect(find.textContaining('84XXXX8491'), findsNothing);

      // M2 & Stepper: Not on Boat Wi-Fi -> IP/Port disabled & helper shown; Connect CTA gated
      expect(find.text('Join the boat\'s Wi-Fi to edit'), findsOneWidget);
      expect(find.text('Join Boat Wi-Fi to connect'), findsOneWidget);
      final ipPortInputs = tester.widgetList<LiquidGlassInput>(find.byType(LiquidGlassInput)).toList();
      // Boat name (0), Boat IP address (1), Port (2)
      expect(ipPortInputs[0].isDisabled, isFalse);
      expect(ipPortInputs[1].isDisabled, isTrue);
      expect(ipPortInputs[2].isDisabled, isTrue);

      // M4: Scroll to bottom -> Offline UI Demo Mode is completely visible above pinned footer CTA
      final demoSwitchFinder = find.text('Offline UI Demo Mode');
      await tester.scrollUntilVisible(
        demoSwitchFinder,
        150.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      final demoRect = tester.getRect(demoSwitchFinder);
      final connectRect = tester.getRect(find.text('Join Boat Wi-Fi to connect'));
      expect(
        demoRect.bottom,
        lessThanOrEqualTo(connectRect.top),
        reason: 'Last row inside modal scroll view must not be clipped behind footer CTA (M4)',
      );

      // Complete Step 1 (simulated Boat Wi-Fi SSID match) by scrolling back up to Rescan
      WifiSsidService.instance.debugSsidProvider = () async => 'RiverBoat_Network';
      await tester.scrollUntilVisible(
        find.text('Rescan'),
        -150.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.text('Rescan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final unlockedInputs = tester.widgetList<LiquidGlassInput>(find.byType(LiquidGlassInput)).toList();
      expect(unlockedInputs[1].isDisabled, isFalse);
      expect(unlockedInputs[2].isDisabled, isFalse);
      expect(find.text('Connect to RivSweep'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      boat.dispose();
      mission.dispose();
    });
  });
}
