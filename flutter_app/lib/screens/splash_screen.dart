import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/database_service.dart';
import '../services/device_location_service.dart';
import '../services/github_release_service.dart';
import '../widgets/liquid_glass.dart';
import 'home_screen.dart';

/// Animated Water-Droplet Apple Liquid Glass Splash Screen.
/// Renders Frame 1 immediately on launch while SQLite Local Vault,
/// Firmware Cache, River Router, and Geolocator initialize asynchronously.
class LiquidGlassSplashScreen extends StatefulWidget {
  /// Optional override in widget tests so animations finish cleanly
  final Duration bootDuration;

  const LiquidGlassSplashScreen({
    super.key,
    this.bootDuration = const Duration(milliseconds: 1150),
  });

  @override
  State<LiquidGlassSplashScreen> createState() => _LiquidGlassSplashScreenState();
}

typedef SplashScreen = LiquidGlassSplashScreen;

class _LiquidGlassSplashScreenState extends State<LiquidGlassSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _progressController;
  late final AnimationController _rippleController;
  late final Animation<double> _progressAnim;
  Timer? _navTimer;
  String _statusMessage = 'Initializing Local Vault...';
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _progressController = AnimationController(
      vsync: this,
      duration: widget.bootDuration,
    );

    _progressAnim = CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeOutCubic,
    )..addListener(() {
        if (!mounted) return;
        final v = _progressController.value;
        final String nextMsg;
        if (v < 0.36) {
          nextMsg = 'Initializing Local Vault...';
        } else if (v < 0.78) {
          nextMsg = 'Loading River Router...';
        } else {
          nextMsg = 'Ready';
        }
        if (nextMsg != _statusMessage) {
          setState(() => _statusMessage = nextMsg);
        }
      });

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_navigated) {
        _navTimer = Timer(const Duration(milliseconds: 80), _revealHomeScreen);
      }
    });

    _bootAsyncSystems();
    _progressController.forward();
  }

  void _bootAsyncSystems() {
    // Non-blocking background initialization
    Future.microtask(() async {
      try {
        await DatabaseService.instance.init();
      } catch (_) {}
      try {
        unawaited(DeviceLocationService.instance.init());
      } catch (_) {}
      try {
        unawaited(GithubReleaseService.instance.fetchReleases(forceRefresh: false));
      } catch (_) {}
    });
  }

  static const MethodChannel _windowChannel =
      MethodChannel('com.falix.river_boat_controller/window');

  Future<void> _revealHomeScreen() async {
    if (!mounted || _navigated) return;
    _navigated = true;
    _rippleController.stop();

    if (!kIsWeb &&
        Platform.isWindows &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        await _windowChannel.invokeMethod('enterMainMode');
        await Future.delayed(const Duration(milliseconds: 50));
      } catch (_) {}
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionDuration: const Duration(milliseconds: 320),
        transitionsBuilder: (_, animation, __, child) {
          final spring = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: spring,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.04, end: 1.0).animate(spring),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _progressController.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactSplash = constraints.maxHeight < 360 || constraints.maxWidth < 520;
          return Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              gradient: const RadialGradient(
                center: Alignment(-0.2, -0.3),
                radius: 1.05,
                colors: [
                  Color(0xFF102A3D),
                  LiquidGlassTheme.glassBackdropGlow,
                  LiquidGlassTheme.glassCanvasBg,
                ],
              ),
              border: isCompactSplash
                  ? Border.all(color: Colors.white.withOpacity(0.24), width: 1.2)
                  : null,
            ),
            child: SafeArea(
              child: isCompactSplash
                  ? _buildWindowsPhotoshopSplash()
                  : _buildFullMobileSplash(),
            ),
          );
        },
      ),
    );
  }

  /// Compact Photoshop-style Floating Splash Window on Windows (460x300)
  Widget _buildWindowsPhotoshopSplash() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Official RivSweep Emblem framed in Glossy Liquid Glass Tile
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: LiquidGlassTheme.accentCyanNav.withOpacity(0.85),
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: LiquidGlassTheme.accentCyanNav.withOpacity(0.32),
                      blurRadius: 24,
                      spreadRadius: 1,
                    ),
                    const BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(10),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/logo/logo_white_bg.png',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 20),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'RivSweep GCS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        shadows: LiquidGlassTheme.glassTextShadow,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'AUTONOMOUS CATAMARAN',
                      style: TextStyle(
                        color: LiquidGlassTheme.accentCyanNav,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'River Litter Recovery & Telemetry Suite',
                      style: TextStyle(
                        color: LiquidGlassTheme.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          _buildProgressFooter(maxWidth: double.infinity),
        ],
      ),
    );
  }

  /// Clean Luminous Liquid Glass Logo Splash on Android Phones & Tablets
  Widget _buildFullMobileSplash() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _rippleController,
                    builder: (_, __) => CustomPaint(
                      size: const Size(220, 220),
                      painter: _LiquidSplashRipplePainter(
                        progress: _rippleController.value,
                      ),
                    ),
                  ),
                  LiquidGlassLens(
                    variant: LiquidGlassVariant.crystalOrb,
                    width: 138,
                    height: 138,
                    borderRadius: BorderRadius.circular(36),
                    accentColor: LiquidGlassTheme.accentCyanNav,
                    customBlur: 10.0,
                    padding: const EdgeInsets.all(10),
                    boxShadow: [
                      BoxShadow(
                        color: LiquidGlassTheme.accentCyanNav.withOpacity(0.28),
                        blurRadius: 34,
                        spreadRadius: 2,
                      ),
                      const BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 28,
                        offset: Offset(0, 12),
                      ),
                    ],
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      padding: const EdgeInsets.all(12),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/logo/logo_white_bg.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'RivSweep GCS',
              style: TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                shadows: LiquidGlassTheme.glassTextShadow,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'AUTONOMOUS RIVER RECOVERY CONTROL',
              style: TextStyle(
                color: LiquidGlassTheme.accentCyanNav,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(height: 28),
            _buildProgressFooter(maxWidth: 280),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressFooter({required double maxWidth}) {
    return AnimatedBuilder(
      animation: _progressAnim,
      builder: (_, __) {
        final pct = (_progressAnim.value * 100).round();
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiquidGlassProgressBar(
                value: _progressAnim.value,
                height: 7.0,
                activeColor: LiquidGlassTheme.accentCyanNav,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _statusMessage,
                      style: const TextStyle(
                        color: LiquidGlassTheme.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      color: LiquidGlassTheme.accentCyanNav,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiquidSplashRipplePainter extends CustomPainter {
  final double progress;

  _LiquidSplashRipplePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 3 concentric expanding liquid-ripple rings
    for (int i = 0; i < 3; i++) {
      final phase = (progress + i / 3.0) % 1.0;
      final radius = 70.0 + (phase * 48.0);
      final opacity = (1.0 - phase).clamp(0.0, 1.0) * 0.42;

      final paint = Paint()
        ..color = Color.lerp(
          LiquidGlassTheme.accentCyanNav,
          Colors.white,
          0.35,
        )!
            .withOpacity(opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 - (phase * 0.6);

      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_LiquidSplashRipplePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
