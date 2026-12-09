import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/boat_provider.dart';
import 'providers/mission_provider.dart';
import 'screens/splash_screen.dart';
import 'services/database_service.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/usb_esp32_slide_popup.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  DatabaseService.instance.ensurePlatformInitializedSync();

  // Catch synchronous and framework build errors
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('[FLUTTER FRAMEWORK ERROR] ${details.exception}');
  };

  // Catch asynchronous and platform channel errors
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[PLATFORM ASYNC ERROR] $error\n$stack');
    return true; // Handled, prevent app crash
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: LiquidGlassTheme.glassCanvasBg,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 400),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0x520C121A),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: LiquidGlassTheme.accentCoralDanger.withOpacity(0.55), width: 1.3),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: LiquidGlassTheme.accentCoralDanger, size: 26),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'RivSweep UI Render Notice',
                      style: TextStyle(
                        color: LiquidGlassTheme.accentCoralDanger,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        details.exceptionAsString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        details.stack?.toString() ?? '',
                        style: const TextStyle(
                          color: LiquidGlassTheme.textMuted,
                          fontSize: 10,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };

  // Non-blocking launch: SplashScreen renders Frame 1 immediately while
  // SQLite, Release Cache, River Router, and Geolocator boot asynchronously.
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
          scaffoldBackgroundColor: LiquidGlassTheme.glassCanvasBg,
          primaryColor: LiquidGlassTheme.accentRiverOlive,
          colorScheme: const ColorScheme.dark(
            primary: LiquidGlassTheme.accentRiverOlive,
            secondary: LiquidGlassTheme.accentCyanNav,
            surface: Color(0xFF0C121A),
            error: LiquidGlassTheme.accentCoralDanger,
          ),
          fontFamily: 'Roboto',
        ),
        builder: (context, child) {
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarIconBrightness: Brightness.light,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (child != null) child,
                Overlay(
                  initialEntries: [
                    OverlayEntry(
                      builder: (_) => const UsbEsp32SlidePopup(),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
        home: const LiquidGlassSplashScreen(),
      ),
    );
  }
}
