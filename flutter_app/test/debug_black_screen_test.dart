import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/home_screen.dart';
import 'package:river_boat_controller/widgets/first_run_setup_dialog.dart';
import 'package:river_boat_controller/widgets/firmware_update_section.dart';

void main() {
  testWidgets('Test FirstRunSetupDialog standalone layout', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BoatProvider()),
          ChangeNotifierProvider(create: (_) => MissionProvider()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: FirstRunSetupDialog(),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(FirstRunSetupDialog), findsOneWidget);
  });

  testWidgets('Test full HomeScreen with FirstRunSetupDialog and DesktopLayout', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BoatProvider()),
          ChangeNotifierProvider(create: (_) => MissionProvider()),
        ],
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    // Pump frame and post-frame callback
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('Test FirmwareAndAppUpdateSection standalone', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BoatProvider()),
          ChangeNotifierProvider(create: (_) => MissionProvider()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FirmwareAndAppUpdateSection(),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(FirmwareAndAppUpdateSection), findsOneWidget);
  });
}
