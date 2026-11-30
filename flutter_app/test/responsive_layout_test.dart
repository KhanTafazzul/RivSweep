import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/home_screen.dart';
import 'package:river_boat_controller/screens/desktop_layout.dart';
import 'package:river_boat_controller/screens/tablet_layout.dart';
import 'package:river_boat_controller/screens/mobile_layout.dart';
import 'package:river_boat_controller/widgets/map_view.dart';

Widget buildTestApp(Size size) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => BoatProvider()),
      ChangeNotifierProvider(create: (_) => MissionProvider()),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: const HomeScreen(),
      ),
    ),
  );
}

void main() {
  testWidgets('Desktop layout renders at 1440x900 without overflow', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(const Size(1440, 900)));
    await tester.pump();

    expect(find.byType(DesktopLayout), findsOneWidget);
    expect(find.byType(TabletLayout), findsNothing);
    expect(find.byType(MobileLayout), findsNothing);
    expect(find.text('RivSweep GCS'), findsWidgets);
    expect(tester.getSize(find.byType(RiverMapView)), const Size(1440, 900));
  });

  testWidgets('Tablet layout renders at 1100x750 (landscape) without overflow', (tester) async {
    tester.view.physicalSize = const Size(800, 750); // width in [600, 960)
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(const Size(800, 750)));
    await tester.pump();

    expect(find.byType(TabletLayout), findsOneWidget);
    expect(find.byType(DesktopLayout), findsNothing);
    expect(find.byType(MobileLayout), findsNothing);
    expect(find.text('RivSweep GCS'), findsWidgets);
    expect(tester.getSize(find.byType(RiverMapView)), const Size(800, 750));
  });

  testWidgets('Mobile layout renders at 390x844 without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(const Size(390, 844)));
    await tester.pump();

    expect(find.byType(MobileLayout), findsOneWidget);
    expect(find.byType(DesktopLayout), findsNothing);
    expect(find.byType(TabletLayout), findsNothing);
    expect(tester.getSize(find.byType(RiverMapView)), const Size(390, 844));
  });
}
