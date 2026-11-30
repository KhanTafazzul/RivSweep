import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/boat_provider.dart';
import 'providers/mission_provider.dart';
import 'services/database_service.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FLUTTER ERROR: ${details.exception}');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Container(
      color: const Color(0xFF0B0E12),
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: Material(
        color: Colors.transparent,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 28),
                  SizedBox(width: 10),
                  Text(
                    'RivSweep UI Render Error',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SelectableText(
                details.exceptionAsString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                details.stack?.toString() ?? '',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };

  try {
    // Initialize SQLite (supports Windows/Linux/macOS FFI + Android native)
    await DatabaseService.instance.init();
  } catch (e) {
    debugPrint('Database init error: $e');
  }

  runApp(const RiverBoatApp());
}

class RiverBoatApp extends StatelessWidget {
  const RiverBoatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => BoatProvider()),
        ChangeNotifierProvider(create: (_) => MissionProvider()),
      ],
      child: MaterialApp(
        title: 'RivSweep GCS',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF101316),
          primaryColor: const Color(0xFF7FA688),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF7FA688),
            secondary: Color(0xFF4DD0E1),
            surface: Color(0xFF181C20),
            error: Color(0xFFFF5252),
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF181C20),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF252B32), width: 1),
            ),
          ),
          sliderTheme: const SliderThemeData(
            trackHeight: 3,
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          fontFamily: 'Roboto',
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
