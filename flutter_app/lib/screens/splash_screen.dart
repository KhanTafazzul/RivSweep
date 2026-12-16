import 'dart:async';
import 'package:flutter/material.dart';

import '../services/database_service.dart';
import '../services/device_location_service.dart';
import '../services/github_release_service.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/liquid_glass.dart';
import 'home_screen.dart';

/// Unified Single-Screen Apple Liquid Glass Opening Experience.
/// Mounts HomeScreen immediately on Frame 1 (no separate dark splash screen
/// or small desktop loading rectangle) with a sleek crystal-transparent
/// refractive glass launch capsule that dissolves smoothly once systems boot.
class LiquidGlassSplashScreen extends StatefulWidget {
  /// Optional override in widget tests so animations finish cleanly
  final Duration bootDuration;

  const LiquidGlassSplashScreen({
    super.key,
    this.bootDuration = const Duration(milliseconds: 1200),
  });

  @override
  State<LiquidGlassSplashScreen> createState() => _LiquidGlassSplashScreenState();
}

typedef SplashScreen = LiquidGlassSplashScreen;

class _LiquidGlassSplashScreenState extends State<LiquidGlassSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  late final Animation<double> _progressAnim;
  Timer? _fadeTimer;
  Timer? _dismissTimer;
  String _statusMessage = 'Initializing Local Vault...';
  bool _fadingOut = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();

    _progressController = AnimationController(
      vsync: this,
      duration: widget.bootDuration,
    );

    _progressAnim = CurvedAnimation(
      parent: _progressController,
      curve: RivSweepTheme.easeOut,
    )..addListener(() {
        if (!mounted) return;
        final v = _progressController.value;
        final String nextMsg;
        if (v < 0.42) {
          nextMsg = 'Initializing Local Vault...';
        } else if (v < 0.82) {
          nextMsg = 'Loading River Router...';
        } else {
          nextMsg = 'Ready';
        }
        if (nextMsg != _statusMessage) {
          setState(() => _statusMessage = nextMsg);
        }
      });

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_fadingOut) {
        _fadeTimer = Timer(const Duration(milliseconds: 60), () {
          if (!mounted) return;
          setState(() => _fadingOut = true);
          _dismissTimer = Timer(const Duration(milliseconds: 260), () {
            if (!mounted) return;
            setState(() => _dismissed = true);
          });
        });
      }
    });

    _bootAsyncSystems();
    _progressController.forward();
  }

  void _bootAsyncSystems() {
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

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _dismissTimer?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const HomeScreen(),
        if (!_dismissed)
          IgnorePointer(
            ignoring: _fadingOut,
            child: AnimatedOpacity(
              opacity: _fadingOut ? 0.0 : 1.0,
              duration: RivSweepTheme.regularDuration,
              curve: RivSweepTheme.easeOut,
              child: AnimatedScale(
                scale: _fadingOut ? 0.96 : 1.0,
                duration: RivSweepTheme.regularDuration,
                curve: RivSweepTheme.easeOut,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Material(
                        type: MaterialType.transparency,
                        child: LiquidGlassLens(
                          variant: LiquidGlassVariant.frostedSheet,
                          borderRadius: BorderRadius.circular(28),
                          padding: const EdgeInsets.symmetric(
                            horizontal: RivSweepTheme.space20,
                            vertical: RivSweepTheme.space16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: RivSweepTheme.borderCard,
                                      border: Border.all(
                                        color: p.rimLightEdge,
                                        width: 1.0,
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(4),
                                    clipBehavior: Clip.antiAlias,
                                    child: Image.asset(
                                      'assets/logo/logo_white_bg.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  const SizedBox(width: RivSweepTheme.space12),
                                  Flexible(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'RivSweep GCS',
                                          style: p.titleScreen,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _statusMessage,
                                          style: p.secondary,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: RivSweepTheme.space12),
                              AnimatedBuilder(
                                animation: _progressAnim,
                                builder: (_, __) {
                                  return LiquidGlassProgressBar(
                                    value: _progressAnim.value,
                                    height: 5.0,
                                    activeColor: p.infoBlue,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
