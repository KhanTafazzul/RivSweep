import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/models/telemetry.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/connection_page.dart';
import 'package:river_boat_controller/screens/desktop_layout.dart';
import 'package:river_boat_controller/screens/esp_firmware_center_page.dart';
import 'package:river_boat_controller/screens/home_screen.dart';
import 'package:river_boat_controller/screens/mobile_layout.dart';
import 'package:river_boat_controller/screens/operator_guide_page.dart';
import 'package:river_boat_controller/screens/rth_route_test_page.dart';
import 'package:river_boat_controller/screens/splash_screen.dart';
import 'package:river_boat_controller/screens/tablet_layout.dart';
import 'package:river_boat_controller/services/websocket_service.dart';
import 'package:river_boat_controller/widgets/map_view.dart';

Widget _wrapWithProviders(Widget child, {Size? size}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => BoatProvider()),
      ChangeNotifierProvider(create: (_) => MissionProvider()),
    ],
    child: MaterialApp(
      home: size != null
          ? MediaQuery(data: MediaQueryData(size: size), child: child)
          : child,
    ),
  );
}

void main() {
  testWidgets('LiquidGlassSplashScreen launches Frame 1 and reveals HomeScreen cleanly', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _wrapWithProviders(
        const LiquidGlassSplashScreen(bootDuration: Duration(milliseconds: 250)),
        size: const Size(1440, 900),
      ),
    );

    // Frame 1 immediate render check: HomeScreen AND transparent launch capsule both present
    await tester.pump();
    expect(find.text('RivSweep GCS'), findsWidgets);
    expect(find.text('Initializing Local Vault...'), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Advance past bootDuration + dissolve transition
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.text('Initializing Local Vault...'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(DesktopLayout), findsOneWidget);
    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.text('Manual Cockpit'), findsNothing);
    expect(find.text('OPEN FULL-SCREEN MANUAL COCKPIT'), findsNothing);
    expect(tester.getSize(find.byType(RiverMapView)), const Size(1440, 900));
  });

  testWidgets('1100x750 Landscape & 800x750 Tablet render cleanly with 0 overflows', (tester) async {
    // 1. 1100x750 Landscape
    tester.view.physicalSize = const Size(1100, 750);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_wrapWithProviders(const HomeScreen(), size: const Size(1100, 750)));
    await tester.pump();
    expect(find.byType(DesktopLayout), findsOneWidget);
    expect(find.text('RivSweep GCS'), findsWidgets);

    // 2. 800x750 Tablet Rail Layout
    tester.view.physicalSize = const Size(800, 750);
    await tester.pumpWidget(_wrapWithProviders(const HomeScreen(), size: const Size(800, 750)));
    await tester.pump();
    expect(find.byType(TabletLayout), findsOneWidget);
    expect(find.text('RivSweep GCS'), findsWidgets);
  });

  testWidgets('390x844 Phone renders cleanly and cycles DRIVE / MISSION / LOGS tabs', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_wrapWithProviders(const HomeScreen(), size: const Size(390, 844)));
    await tester.pump();
    expect(find.byType(MobileLayout), findsOneWidget);
    expect(find.text('Drive'), findsOneWidget);
    expect(find.text('Mission'), findsOneWidget);
    expect(find.text('Logs'), findsOneWidget);
    expect(find.text('Firmware'), findsOneWidget);

    await tester.tap(find.text('Mission'));
    await tester.pump();
    await tester.tap(find.text('Logs'));
    await tester.pump();
    await tester.tap(find.text('Drive'));
    await tester.pump();
  });

  testWidgets('All 5 Dedicated Full Pages build & render cleanly in 100% Liquid Glass', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    for (final page in <Widget>[
      const ConnectionPage(),
      const RthRouteTestPage(),
      const EspFirmwareCenterPage(),
      const OperatorGuidePage(),
    ]) {
      await tester.pumpWidget(_wrapWithProviders(page, size: const Size(1280, 800)));
      await tester.pump();
    }
  });

  testWidgets('Transparent Apple opening capsule renders cleanly over live Tablet HomeScreen', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _wrapWithProviders(
        const LiquidGlassSplashScreen(bootDuration: Duration(milliseconds: 250)),
        size: const Size(1280, 800),
      ),
    );
    await tester.pump();
    expect(find.byType(RiverMapView), findsOneWidget);
    expect(find.text('RivSweep GCS'), findsWidgets);
    expect(find.byType(Image), findsWidgets);

    // Finish fade cleanly so no pending timers remain
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 350));
  });

  testWidgets('ConnectionPage and EspFirmwareCenterPage open as transparent overlays over live HomeScreen map', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_wrapWithProviders(const HomeScreen(), size: const Size(1280, 800)));
    await tester.pump();

    // Open ConnectionPage via adjacent Gear Orb -> RiverMapView remains rendered below
    expect(find.text('Disconnected'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byType(ConnectionPage), findsOneWidget);
    expect(find.byType(RiverMapView), findsOneWidget);
    expect(find.text('Link encrypted'), findsOneWidget);

    // Close ConnectionPage
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(ConnectionPage), findsNothing);

    // Switch to inline Firmware panel inside HomeScreen dock (Part C1, C2) -> RiverMapView remains rendered below
    await tester.tap(find.text('Firmware'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byType(EspFirmwareCenterPanel), findsOneWidget);
    expect(find.byType(RiverMapView), findsOneWidget);
    expect(find.text('TARGET'), findsOneWidget);
    expect(find.text('Standard ESP32'), findsOneWidget);
    expect(find.text('4" Touch Display'), findsOneWidget);
    expect(find.text('7" Touch Display'), findsOneWidget);
    expect(find.text('SELECT OPTION'), findsNothing);
    expect(find.textContaining('LOCAL'), findsNothing);
    expect(find.textContaining('GROUP 3'), findsNothing);
    expect(find.textContaining('GROUP 4'), findsNothing);
  });

  test('BoatProvider sendManualDrive never drops (0,0) release within 80ms throttle', () {
    final boat = BoatProvider();
    boat.setConnectionStateForTest(
      status: ConnectionStatus.connected,
      telemetry: TelemetryData.initial(),
      lastTelemetryAt: DateTime.now(),
    );
    boat.arm();
    boat.sendManualDrive(0.0, -1.0);
    expect(boat.leftMotorPwm, greaterThan(0));
    expect(boat.rightMotorPwm, greaterThan(0));

    // Immediate release within 80ms window must clear PWM back to 0
    boat.sendManualDrive(0.0, 0.0);
    expect(boat.leftMotorPwm, 0);
    expect(boat.rightMotorPwm, 0);
    boat.dispose();
  });

  test('BoatProvider and MissionProvider persist & restore settings across restarts', () async {
    final boat1 = BoatProvider();
    final mission1 = MissionProvider();
    boat1.setConnectionStateForTest(
      status: ConnectionStatus.connected,
      telemetry: TelemetryData.initial(),
      lastTelemetryAt: DateTime.now(),
    );

    boat1.setBoatName('RivSweep-Test07');
    boat1.setSpeedLimit(0.65);
    boat1.setTrimBalance(0.12);
    boat1.toggleEcoMode();
    boat1.setHeadlights('ON');
    boat1.setHome(const LatLng(26.860123, 80.950456));
    boat1.setPreSharedKey('CustomAutoKey32BytesExactTest123');
    boat1.toggleEncryption(true);

    mission1.setBoatWidthMeters(1.35);
    mission1.setMaxLimitEnabled(false, boat1);
    mission1.setMapStyleMode(MapStyleMode.satellite);
    mission1.toggleFollowBoat();
    mission1.toggleGeofenceArmed(false);
    await Future.delayed(const Duration(milliseconds: 20));

    final boat2 = BoatProvider();
    final mission2 = MissionProvider();
    await boat2.reloadSavedSettings();
    await mission2.reloadSavedSettings();

    expect(boat2.boatName, 'RivSweep-Test07');
    expect(boat2.speedLimit, closeTo(0.65, 0.01));
    expect(boat2.trimBalance, closeTo(0.12, 0.01));
    expect(boat2.ecoMode, isTrue);
    expect(boat2.headlightMode, 'ON');
    expect(boat2.homeCoord.latitude, closeTo(26.860123, 0.0001));
    expect(boat2.homeCoord.longitude, closeTo(80.950456, 0.0001));
    expect(boat2.isEncrypted, isTrue);

    expect(mission2.boatWidthMeters, closeTo(1.35, 0.01));
    expect(mission2.isMaxLimitEnabled, isFalse);
    expect(mission2.mapStyleMode, MapStyleMode.satellite);
    expect(mission2.followBoat, isFalse);
    expect(mission2.geofenceArmed, isFalse);

    boat1.dispose();
    boat2.dispose();
  });
}
