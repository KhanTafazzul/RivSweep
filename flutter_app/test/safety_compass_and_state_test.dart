import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:river_boat_controller/models/telemetry.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/services/compass_heading_service.dart';
import 'package:river_boat_controller/services/crypto_service.dart';
import 'package:river_boat_controller/services/database_service.dart';
import 'package:river_boat_controller/services/websocket_service.dart';
import 'package:river_boat_controller/services/wifi_ssid_service.dart';
import 'package:river_boat_controller/widgets/catamaran_marker.dart';
import 'package:river_boat_controller/widgets/glass_control_dock.dart';
import 'package:river_boat_controller/widgets/hud_pills.dart';
import 'package:river_boat_controller/widgets/liquid_glass.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    WifiSsidService.instance.debugSsidProvider = null;
  });

  group('Part D10 — Compass, Declination, Stale Transitions & Screen Angle', () {
    test('Angle wrap & shortest-path low-pass filter cross 0°/360° smoothly', () {
      expect(CompassHeadingMath.wrap360(-10.0), 350.0);
      expect(CompassHeadingMath.wrap360(370.0), 10.0);
      expect(CompassHeadingMath.shortestDeltaDeg(355.0, 5.0), 10.0);
      expect(CompassHeadingMath.shortestDeltaDeg(5.0, 355.0), -10.0);

      // 50% step from 355° toward 5° must pass through 0°, NOT 180°
      final filtered = CompassHeadingMath.lowPassAngleDeg(355.0, 5.0, alpha: 0.5);
      expect(filtered, closeTo(0.0, 0.001));

      final filteredReverse = CompassHeadingMath.lowPassAngleDeg(2.0, 354.0, alpha: 0.5);
      expect(filteredReverse, closeTo(358.0, 0.001));
    });

    test('Magnetic declination computes expected East/West offsets by longitude', () {
      // North-Eastern US / Atlantic (~74°W) -> Westward (negative) declination
      final nyDecl = CompassHeadingMath.magneticDeclinationDeg(40.7, -74.0);
      // US West Coast (~122°W) -> Eastward (positive) declination
      final sfDecl = CompassHeadingMath.magneticDeclinationDeg(37.7, -122.4);
      expect(nyDecl, isNegative);
      expect(sfDecl, isPositive);
    });

    test('Heading blending switches to GPS+IMU above 0.6 m/s and formats cardinal', () {
      final stationary = CompassHeadingMath.fuseHeading(
        imuMagneticYawDeg: 247.0,
        declinationDeg: 0.0,
        speedMps: 0.2,
        gpsCourseDeg: 90.0,
      );
      expect(stationary.source, 'IMU');
      expect(stationary.trueHeadingDeg, closeTo(247.0, 0.01));
      expect(CompassHeadingMath.formatHeadingCardinal(247.0), '247° WSW');

      final underway = CompassHeadingMath.fuseHeading(
        imuMagneticYawDeg: 200.0,
        declinationDeg: 0.0,
        speedMps: 1.2,
        gpsCourseDeg: 220.0,
      );
      expect(underway.source, 'GPS+IMU');
      expect(underway.trueHeadingDeg, closeTo(213.0, 0.01));
    });

    test('Screen angle subtracts map bearing across cardinal map rotations', () {
      expect(CompassHeadingMath.trueHeadingToScreenAngleDeg(90.0, 0.0), 90.0);
      expect(CompassHeadingMath.trueHeadingToScreenAngleDeg(90.0, 45.0), 45.0);
      expect(CompassHeadingMath.trueHeadingToScreenAngleDeg(30.0, 90.0), 300.0);
      expect(CompassHeadingMath.trueHeadingToScreenAngleDeg(270.0, 180.0), 90.0);
      expect(CompassHeadingMath.trueHeadingToScreenAngleDeg(10.0, 270.0), 100.0);
    });

    test('Stick status transitions cleanly between liveGreen, turningAmber (>15°/s), and staleGrey', () {
      final steady = CompassHeadingMath.evaluate(
        imuMagneticYawDeg: 100.0,
        lat: 26.86,
        lng: 80.94,
        speedMps: 0.4,
        mapBearingDeg: 0.0,
        hasLiveTelemetry: true,
        telemetryAge: const Duration(milliseconds: 250),
        previousSmoothedHeadingDeg: 100.0,
        dtSeconds: 1.0,
      );
      expect(steady.stickStatus, HeadingStickStatus.liveGreen);

      final rapidTurn = CompassHeadingMath.evaluate(
        imuMagneticYawDeg: 145.0,
        lat: 26.86,
        lng: 80.94,
        speedMps: 0.4,
        mapBearingDeg: 0.0,
        hasLiveTelemetry: true,
        telemetryAge: const Duration(milliseconds: 250),
        previousSmoothedHeadingDeg: 100.0,
        dtSeconds: 1.0,
      );
      expect(rapidTurn.stickStatus, HeadingStickStatus.turningAmber);

      final stale = CompassHeadingMath.evaluate(
        imuMagneticYawDeg: 145.0,
        lat: 26.86,
        lng: 80.94,
        speedMps: 0.4,
        mapBearingDeg: 0.0,
        hasLiveTelemetry: false,
        telemetryAge: const Duration(seconds: 12),
        previousSmoothedHeadingDeg: 145.0,
        dtSeconds: 1.0,
      );
      expect(stale.stickStatus, HeadingStickStatus.staleGrey);
      expect(stale.ageText, '12 s ago');
    });
  });

  group('Parts A & B — State Machine, Safety Gating, ARM, Dead-Man & Pre-Flight', () {
    test('A1/B1/B2/B4: Disconnected & Stale state block all DRIVE controls and show No data / 3 failing checks', () {
      var now = DateTime(2026, 12, 9, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      addTearDown(boat.dispose);

      expect(boat.connectionStatus, ConnectionStatus.disconnected);
      expect(boat.hasLiveFeed, isFalse);
      expect(boat.areDriveControlsEnabled, isFalse);
      expect(boat.controlDisabledReason, 'Not connected');
      expect(boat.preLaunchSummaryText, '3 checks failing: GPS, IMU, Battery');

      // Attempting any physical command while disconnected has zero effect
      boat.arm();
      expect(boat.isArmed, isFalse);
      boat.sendManualDrive(0.0, -1.0);
      expect(boat.leftMotorPwm, 0);
      expect(boat.rightMotorPwm, 0);
      final prevLimit = boat.speedLimit;
      boat.setSpeedLimit(0.5);
      expect(boat.speedLimit, prevLimit);
      boat.sendConveyor(1);
      expect(boat.telemetry.conveyor, 0);
      boat.toggleAnchor();
      expect(boat.telemetry.mode, 'MANUAL');

      // Connect + fresh telemetry -> still zero thrust until ARMED
      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial(),
        lastTelemetryAt: now,
      );
      expect(boat.areDriveControlsEnabled, isTrue);
      expect(boat.isArmed, isFalse);
      boat.sendManualDrive(0.0, -1.0);
      expect(boat.leftMotorPwm, 0);
      expect(boat.rightMotorPwm, 0);

      // Advance clock by 2100ms -> telemetry becomes stale (>= 2s), transitions to LOST & disarms
      boat.arm();
      expect(boat.isArmed, isTrue);
      now = now.add(const Duration(milliseconds: 2100));
      boat.runSafetyWatchdogTick();

      expect(boat.connectionStatus, ConnectionStatus.lost);
      expect(boat.isTelemetryFresh, isFalse);
      expect(boat.areDriveControlsEnabled, isFalse);
      expect(boat.controlDisabledReason, 'Telemetry stale');
      expect(boat.isArmed, isFalse);
      expect(boat.leftMotorPwm, 0);
      expect(boat.rightMotorPwm, 0);
    });

    test('A2/A3: Explicit ARM allows thrust, 60s idle auto-disarms, and 500ms dead-man zeroes motors', () {
      var now = DateTime(2026, 12, 9, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      addTearDown(boat.dispose);

      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial(),
        lastTelemetryAt: now,
      );

      boat.arm();
      expect(boat.isArmed, isTrue);

      boat.sendManualDrive(0.0, -1.0);
      expect(boat.leftMotorPwm, 255);
      expect(boat.rightMotorPwm, 255);

      // Keep telemetry fresh, but pause joystick updates for 550ms -> Dead-man cuts motors!
      now = now.add(const Duration(milliseconds: 550));
      boat.setConnectionStateForTest(status: ConnectionStatus.connected, lastTelemetryAt: now);
      boat.runSafetyWatchdogTick();
      expect(boat.leftMotorPwm, 0);
      expect(boat.rightMotorPwm, 0);
      expect(boat.deadmanWarning, contains('500ms'));

      // 60s idle -> auto-disarm
      now = now.add(const Duration(seconds: 61));
      boat.setConnectionStateForTest(status: ConnectionStatus.connected, lastTelemetryAt: now);
      boat.runSafetyWatchdogTick();
      expect(boat.isArmed, isFalse);
    });

    test('A7: TEST RTH ROUTE disabled unless connected, disarmed, and stationary', () {
      var now = DateTime(2026, 12, 9, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      addTearDown(boat.dispose);

      expect(boat.isSafeForRouteTest, isFalse);
      expect(boat.routeTestDisabledReason, 'Not connected');

      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: TelemetryData.initial().copyWith(speed: 0.0),
        lastTelemetryAt: now,
      );
      expect(boat.isSafeForRouteTest, isTrue);

      boat.arm();
      expect(boat.isSafeForRouteTest, isFalse);
      expect(boat.routeTestDisabledReason, 'Disarm motors first');
    });

    test('B5: connectOneClick refuses Wi-Fi connection loop until on Boat Wi-Fi SSID', () async {
      final boat = BoatProvider();
      addTearDown(boat.dispose);

      WifiSsidService.instance.debugSsidProvider = () async => 'HomeRouter_5G';
      final ok = await boat.connectOneClick();
      expect(ok, isFalse);
      expect(boat.isOnBoatWifi, isFalse);
      expect(boat.connectionError, contains('RiverBoat_Network'));
      expect(boat.connectionStatus, ConnectionStatus.disconnected);
    });

    test('C8/F2/H3: Phone masking, per-boat passphrase generation & sanitized audit logs', () async {
      expect(BoatCryptoService.maskPhoneNumber('8423128491'), '84XXXX8491');
      final p1 = BoatCryptoService.generateSoftApPassword();
      final p2 = BoatCryptoService.generateSoftApPassword();
      expect(p1.length, greaterThanOrEqualTo(12));
      expect(p1, isNot(equals('rivercleaner')));
      expect(p1, isNot(equals(p2)));

      await DatabaseService.instance.logOperatorAction('ARM', 'Operator 8423128491 armed pass=secret123');
      final logs = await DatabaseService.instance.getOperatorActionLogs(limit: 5);
      expect(logs.first['details'], isNot(contains('8423128491')));
      expect(logs.first['details'], isNot(contains('secret123')));
    });

    test('Offline / unfixed GPS (0,0) and missing sensors never teleport map or show fake compass', () {
      final now = DateTime(2026, 12, 9, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      addTearDown(boat.dispose);

      final bareBoard = TelemetryData.fromJson({
        'lat': 0.0,
        'lng': 0.0,
        'gps_fix': false,
        'yaw': 0.0,
        'speed': 0.0,
        'turbidity': 0.0,
        'battery_pct': 0.0,
        'battery_v': 0.0,
        'driver_temp': 0.0,
        'imu_ok': false,
        'gps_ok': false,
        'batt_ok': false,
        'temp_ok': false,
        'turb_ok': false,
        'sensor_err': 'No IMU,No GPS,No Batt,No Temp,No Turb',
      });

      boat.setConnectionStateForTest(
        status: ConnectionStatus.connected,
        telemetry: bareBoard,
        lastTelemetryAt: now,
      );

      expect(boat.effectiveBoatMapPos.latitude, closeTo(boat.homeCoord.latitude, 0.01));
      expect(boat.distanceToHomeMeters, 0.0);
      expect(boat.isHeadingAvailable, isFalse);

      final sol = boat.evaluateHeadingForBearing(0.0);
      expect(sol.isAvailable, isFalse);
      expect(sol.activeSource, 'NO IMU');
      expect(sol.cardinalText, 'No sensor');
      expect(boat.failingPreLaunchChecks, containsAll(['GPS', 'IMU', 'Battery']));
    });

    testWidgets('Widget proof (A1, A4, A6, B2, B3, B4, C1, C3): UI shows No data, disabled DRIVE, E-STOP & grey PNR when disconnected', (tester) async {
      final now = DateTime(2026, 12, 9, 12, 0, 0);
      final boat = BoatProvider(clock: () => now);
      final mission = MissionProvider();

      var tabIndex = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: boat),
            ChangeNotifierProvider.value(value: mission),
          ],
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                return Scaffold(
                  body: Stack(
                    children: [
                      Column(
                        children: [
                          const HudTelemetryRow(),
                          DynamicStopStartPill(isStopped: true, onTap: boat.emergencyStop),
                          Expanded(
                            child: GlassControlDock(
                              selectedTab: tabIndex,
                              onTabChanged: (idx) => setState(() => tabIndex = idx),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('No data'), findsWidgets);
      expect(find.text('E-STOP (all motors)'), findsOneWidget);
      expect(find.textContaining('Not connected'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Stop conveyor'),
        150.0,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Stop conveyor'), findsOneWidget);

      // Verify Logs tab renders L2 readiness summary ('Connect to check readiness') and Firmware tab shows L1 'Up to date'
      await tester.tap(find.text('Logs'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.text('Connect to check readiness'), findsWidgets);
      await tester.tap(find.text('Firmware'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.scrollUntilVisible(
        find.textContaining('Up to date'),
        150.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Up to date'), findsOneWidget);

      // Disconnected marker renders "last seen" age badge (B3)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CatamaranMapMarker(
                yaw: 45,
                hasLiveFeed: false,
                lastSeenAgeText: '3 min ago',
                headingSolution: CompassHeadingMath.evaluate(
                  imuMagneticYawDeg: 45,
                  lat: 26.86,
                  lng: 80.94,
                  speedMps: 0.0,
                  mapBearingDeg: 0.0,
                  hasLiveTelemetry: false,
                  telemetryAge: const Duration(minutes: 3),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('last seen 3 min ago'), findsOneWidget);

      // Offline + received PNR telemetry shows grey "Last known position, PNR not evaluated" (A4)
      boat.setConnectionStateForTest(
        status: ConnectionStatus.lost,
        telemetry: TelemetryData.initial().copyWith(batteryPct: 12.0),
        lastTelemetryAt: now.subtract(const Duration(seconds: 5)),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: boat),
            ChangeNotifierProvider.value(value: mission),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  HudSafetyAlertBanner(top: 10, left: 10, right: 10),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Last known position, PNR not evaluated'), findsOneWidget);
      expect(find.text('Point of No Return reached, return home now'), findsNothing);

      // Unmount widget tree and cancel BoatProvider's 150ms watchdog cleanly before ending testWidgets
      await tester.pumpWidget(const SizedBox.shrink());
      boat.dispose();
      mission.dispose();
    });
  });
}
