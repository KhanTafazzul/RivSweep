import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/connection_page.dart';
import 'package:river_boat_controller/screens/tablet_layout.dart';
import 'package:river_boat_controller/services/github_release_service.dart';
import 'package:river_boat_controller/theme/rivsweep_theme.dart';

const String _kOutDir =
    r'C:\Users\khant\.gemini\antigravity\brain\e6c1fefd-22f8-435d-8b6a-12610e259baf';

Future<void> _loadRealBundledFonts() async {
  final inter = FontLoader('Inter');
  for (final file in [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
  ]) {
    final bytes = File(file).readAsBytesSync();
    inter.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await inter.load();

  final mono = FontLoader('JetBrainsMono');
  for (final file in [
    'assets/fonts/JetBrainsMono-Regular.ttf',
    'assets/fonts/JetBrainsMono-Medium.ttf',
    'assets/fonts/JetBrainsMono-SemiBold.ttf',
  ]) {
    final bytes = File(file).readAsBytesSync();
    mono.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await mono.load();

  final materialIconFile = File(
    r'C:\SchoolOs\schoolos\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
  );
  if (materialIconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(Future.value(ByteData.sublistView(materialIconFile.readAsBytesSync())));
    await icons.load();
  }
}

void _mockPathProvider() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final tmpDir = Directory.systemTemp.createTempSync('rivsweep_shot_').path;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async => tmpDir);
}

Future<void> _saveBoundaryPng(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 220));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      final file = File('$_kOutDir\\$fileName');
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    _mockPathProvider();
    await _loadRealBundledFonts();
    GithubReleaseService.instance.setReleasesForTest([
      GithubRelease(
        id: 150,
        tagName: 'v1.5.0',
        name: 'RivSweep v1.5.0',
        body: '- Real-sensor strict telemetry validation\n- Water-Only A* Return-Home routing',
        publishedAt: DateTime(2026, 12, 16),
        isLatest: true,
        assets: const [],
      ),
    ]);
  });

  testWidgets('Capture After tablet landscape screenshots in Normal & High-Brightness modes',
      (tester) async {
    const size = Size(1280, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final boundaryKey = GlobalKey();
    final boat = BoatProvider();
    final mission = MissionProvider();

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MultiProvider(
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
                  home: const TabletLayout(),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 220));

    // Normal mode
    mission.setHighBrightnessMode(false);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_normal_drive.png');

    await tester.tap(find.text('Mission').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_normal_mission.png');

    await tester.tap(find.text('Logs').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_normal_logs.png');

    await tester.tap(find.text('Firmware').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_normal_firmware.png');

    // Open Connection modal over normal TabletLayout
    await tester.tap(find.byTooltip('Connection and Operator Settings').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ConnectionPage), findsOneWidget);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_normal_conn.png');

    // Close modal, switch to High-Brightness Mode
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pump();
    expect(find.byType(ConnectionPage), findsNothing);

    mission.setHighBrightnessMode(true);
    await tester.pump();

    await tester.tap(find.text('Drive').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_bright_drive.png');

    await tester.tap(find.text('Logs').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_bright_logs.png');

    await tester.tap(find.text('Firmware').first);
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_bright_firmware.png');

    await tester.tap(find.byTooltip('Connection and Operator Settings').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _saveBoundaryPng(tester, boundaryKey, 'after_tablet_bright_conn.png');

    await tester.pumpWidget(const SizedBox.shrink());
    boat.dispose();
    mission.dispose();
  });
}
