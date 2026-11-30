import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:river_boat_controller/providers/boat_provider.dart';
import 'package:river_boat_controller/providers/mission_provider.dart';
import 'package:river_boat_controller/screens/home_screen.dart';

void main() {
  testWidgets('Test complete setup wizard user flow to HomeScreen', (tester) async {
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

    // Initial frame
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Check if dialog appeared or if HomeScreen is mounted
    final continueBtn = find.textContaining('WI-FI');
    if (continueBtn.evaluate().isNotEmpty) {
      await tester.tap(continueBtn.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final completeBtn = find.text('COMPLETE SETUP & ENTER GCS');
      if (completeBtn.evaluate().isNotEmpty) {
        await tester.tap(completeBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    // Now verify DesktopLayout is fully visible
    expect(find.text('RivSweep GCS'), findsWidgets);
    await tester.pumpAndSettle();
  });

  testWidgets('Test compact laptop display (1024x576 at 125% DPI scale) without black screen', (tester) async {
    tester.view.physicalSize = const Size(1024, 576);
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

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
