import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/boat_provider.dart';
import 'providers/mission_provider.dart';
import 'screens/splash_screen.dart';
import 'services/database_service.dart';
import 'theme/rivsweep_theme.dart';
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
    const p = RivSweepPalette.dark;
    return Material(
      color: p.canvasBg,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 400),
          margin: const EdgeInsets.all(RivSweepTheme.space24),
          padding: const EdgeInsets.all(RivSweepTheme.space20),
          decoration: BoxDecoration(
            color: p.panelSurface,
            borderRadius: RivSweepTheme.borderPanel,
            border: Border.all(color: p.faultRed, width: 1.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.faultRed, size: 24),
                  const SizedBox(width: RivSweepTheme.space12),
                  Expanded(
                    child: Text(
                      'RivSweep render notice',
                      style: p.titleScreen.copyWith(color: p.faultRed),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: RivSweepTheme.space12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        details.exceptionAsString(),
                        style: p.technical.copyWith(color: p.textPrimary),
                      ),
                      const SizedBox(height: RivSweepTheme.space12),
                      SelectableText(
                        details.stack?.toString() ?? '',
                        style: p.secondary.copyWith(fontFamily: RivSweepTheme.monoFont),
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
      child: Builder(
        builder: (ctx) {
          final highBrightness = ctx.watch<MissionProvider>().highBrightnessMode;
          final palette = RivSweepTheme.paletteFor(highBrightness: highBrightness);
          return RivSweepThemeScope(
            palette: palette,
            child: MaterialApp(
              title: 'RivSweep GCS',
              debugShowCheckedModeBanner: false,
              theme: RivSweepTheme.buildThemeData(highBrightness: highBrightness),
              builder: (context, child) {
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: SystemUiOverlayStyle(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness:
                        highBrightness ? Brightness.dark : Brightness.light,
                    statusBarBrightness:
                        highBrightness ? Brightness.light : Brightness.dark,
                    systemNavigationBarColor: Colors.transparent,
                    systemNavigationBarDividerColor: Colors.transparent,
                    systemNavigationBarIconBrightness:
                        highBrightness ? Brightness.dark : Brightness.light,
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
        },
      ),
    );
  }
}
