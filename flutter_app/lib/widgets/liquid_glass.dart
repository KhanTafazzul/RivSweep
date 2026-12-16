import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../theme/rivsweep_theme.dart';

// ====================================================================
// 1. WATER-DROPLET APPLE LIQUID GLASS THEME & TOKENS
// ====================================================================

enum LiquidGlassVariant {
  crystalOrb,   // sigma 5, 8% white tint — floating buttons & orbs
  frostedSheet, // sigma 15, 16% cool slate tint — panels, bars, dialogs
  recessedWell, // no nested blur, 5% white tint — inner well groups
}

enum LiquidGlassKind {
  outerPanel, // 26px squircle
  card,       // 16px squircle
  capsule,    // 999px pill
}

class LiquidGlassTheme {
  // Single-source forwarding to RivSweepTheme / RivSweepPalette (T0.1 - T0.7)
  static const Color glassCanvasBg = Color(0xFF080C12);
  static const Color glassBackdropGlow = Color(0xFF0D131D);
  static const Color glassSmokedDark = Color(0x14070D16); // ~8% clear water-droplet crystal tint
  static const Color glassCrystalOrb = Color(0x12FFFFFF); // ~7% optical droplet tint
  static const Color glassRecessedWell = Color(0x140A121E); // ~8% clear recessed glass
  static const Color glassFrostedLight = Color(0x6AF4F7FB);
  static const Color glassSurfacePrimary = Color(0x14070D16);
  static const Color glassSurfaceElevated = Color(0x28142236);

  // Strict 5-Color Semantics (T0.4)
  static const Color accentRiverOlive = Color(0xFF22C55E); // Green: safe/active
  static const Color accentRiverOliveDark = Color(0xFF15803D);
  static const Color accentCyanNav = Color(0xFF38BDF8); // Blue: selection/info
  static const Color accentAmberWarn = Color(0xFFF59E0B); // Amber: warning/action
  static const Color accentCoralDanger = Color(0xFFEF4444); // Red: fault/E-STOP only

  // Text Colors (T0.4, T0.6 & >= 4.5:1 outdoor legibility)
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFFCBD5E1);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color textLightMode = Color(0xFF0B1220);

  static const List<Shadow> glassTextShadow = [
    Shadow(color: Color(0x88060A10), blurRadius: 3, offset: Offset(0, 1)),
  ];

  static const BorderRadius radiusOuterPanel = RivSweepTheme.borderPanel;
  static const BorderRadius radiusInnerCard = RivSweepTheme.borderCard;
  static const BorderRadius radiusCapsule = RivSweepTheme.borderPill;

  static List<BoxShadow> get ambientShadow => const [
        BoxShadow(
          color: Color(0x3D000000),
          blurRadius: 16.0,
          spreadRadius: 0.0,
          offset: Offset(0, 6),
        ),
      ];

  // Typography Scale forwarded to RivSweepPalette.dark (T0.3 & T0.6: min 12px)
  static const TextStyle appTitle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.25,
  );
  static const TextStyle sectionHeader = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.72,
    color: textSecondary,
    height: 1.2,
  );
  static const TextStyle cardTitle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.4,
  );
  static const TextStyle body = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textPrimary,
    height: 1.45,
  );
  static const TextStyle buttonLabel = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.2,
  );
  static const TextStyle telemetryReadout = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
    height: 1.2,
  );

  static const Curve springCurve = RivSweepTheme.easeOut;
  static const Duration fastMotion = RivSweepTheme.fastDuration;
  static const Duration regularMotion = RivSweepTheme.regularDuration;
}

// ====================================================================
// 2. LIQUID GLASS SCOPE (PREVENTS NESTED BACKDROP FILTER STALLS)
// ====================================================================

class GlassBackdropFrame {
  final ui.Image image;
  final RenderBox hostBox;
  final Size logicalSize;

  const GlassBackdropFrame({
    required this.image,
    required this.hostBox,
    required this.logicalSize,
  });
}

class GlassBackdropRegistry {
  GlassBackdropRegistry._();
  static final GlassBackdropRegistry instance = GlassBackdropRegistry._();

  final ValueNotifier<GlassBackdropFrame?> frameNotifier =
      ValueNotifier<GlassBackdropFrame?>(null);

  ui.FragmentProgram? _cachedProgram;
  bool _programLoading = false;
  void Function({bool settleTiles})? _captureRequester;

  ui.FragmentProgram? get program => _cachedProgram;

  void requestCapture({bool settleTiles = false}) {
    _captureRequester?.call(settleTiles: settleTiles);
  }

  void ensureProgramLoaded() {
    if (_cachedProgram != null || _programLoading) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _programLoading = true;
    ui.FragmentProgram.fromAsset('assets/shaders/apple_liquid_glass.frag').then((p) {
      _cachedProgram = p;
      // Trigger repaint across attached refractive lenses once shader finishes compiling.
      final cur = frameNotifier.value;
      if (cur != null) {
        frameNotifier.value = GlassBackdropFrame(
          image: cur.image,
          hostBox: cur.hostBox,
          logicalSize: cur.logicalSize,
        );
      }
    }).catchError((_) {
      _programLoading = false;
    });
  }
}

/// Captures the background scene (`RiverMapView`) cleanly whenever its subtree paints
/// so floating Liquid Glass sheets & orbs perform real GPU optical refraction on both
/// Windows Desktop (Skia) and Android (Impeller).
class GlassBackdropHost extends StatefulWidget {
  final Widget background;
  final Widget overlay;

  const GlassBackdropHost({
    super.key,
    required this.background,
    required this.overlay,
  });

  @override
  State<GlassBackdropHost> createState() => _GlassBackdropHostState();
}

class _GlassBackdropHostState extends State<GlassBackdropHost> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _captureScheduled = false;
  bool _disposed = false;
  GlassBackdropFrame? _ownedFrame;
  Timer? _settleTimer1;
  Timer? _settleTimer2;
  Timer? _startupSettle1;
  Timer? _startupSettle2;

  @override
  void initState() {
    super.initState();
    GlassBackdropRegistry.instance.ensureProgramLoaded();
    GlassBackdropRegistry.instance._captureRequester = _requestCaptureFromExternal;
    _scheduleCapture();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      // Catch initial network tile arrivals shortly after mount.
      _startupSettle1 = Timer(const Duration(milliseconds: 500), _scheduleCapture);
      _startupSettle2 = Timer(const Duration(milliseconds: 1400), _scheduleCapture);
    }
  }

  void _requestCaptureFromExternal({bool settleTiles = false}) {
    _scheduleCapture();
    if (settleTiles && !Platform.environment.containsKey('FLUTTER_TEST')) {
      _settleTimer1?.cancel();
      _settleTimer2?.cancel();
      _settleTimer1 = Timer(const Duration(milliseconds: 300), _scheduleCapture);
      _settleTimer2 = Timer(const Duration(milliseconds: 850), _scheduleCapture);
    }
  }

  void _scheduleCapture() {
    if (_disposed || _captureScheduled) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _captureScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _captureScheduled = false;
      if (_disposed || !mounted) return;
      _captureNow();
    });
  }

  void _captureNow() {
    final ctx = _boundaryKey.currentContext;
    if (ctx == null) return;
    final ro = ctx.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) return;
    if (ro.size.isEmpty) return;

    ui.Image? captured;
    try {
      captured = ro.toImageSync(pixelRatio: 0.75);
    } catch (_) {
      return;
    }

    final prev = _ownedFrame;
    final next = GlassBackdropFrame(
      image: captured,
      hostBox: ro,
      logicalSize: ro.size,
    );
    _ownedFrame = next;
    GlassBackdropRegistry.instance.frameNotifier.value = next;

    if (prev != null && prev.image != captured) {
      // Wait 2 frames before releasing the previous GPU texture cleanly.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          prev.image.dispose();
        });
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _settleTimer1?.cancel();
    _settleTimer2?.cancel();
    _startupSettle1?.cancel();
    _startupSettle2?.cancel();
    if (GlassBackdropRegistry.instance._captureRequester == _requestCaptureFromExternal) {
      GlassBackdropRegistry.instance._captureRequester = null;
    }
    final owned = _ownedFrame;
    _ownedFrame = null;
    if (owned != null &&
        GlassBackdropRegistry.instance.frameNotifier.value?.image == owned.image) {
      GlassBackdropRegistry.instance.frameNotifier.value = null;
    }
    if (owned != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        owned.image.dispose();
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: _BackdropPaintSpy(
            onPainted: _scheduleCapture,
            child: widget.background,
          ),
        ),
        Positioned.fill(child: widget.overlay),
      ],
    );
  }
}

class _BackdropPaintSpy extends SingleChildRenderObjectWidget {
  final VoidCallback onPainted;

  const _BackdropPaintSpy({
    required this.onPainted,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBackdropPaintSpy(onPainted);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBackdropPaintSpy renderObject,
  ) {
    renderObject.onPainted = onPainted;
  }
}

class _RenderBackdropPaintSpy extends RenderProxyBox {
  VoidCallback onPainted;

  _RenderBackdropPaintSpy(this.onPainted);

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPainted();
  }
}

class _RefractiveGlassSurface extends SingleChildRenderObjectWidget {
  final BorderRadius borderRadius;
  final Color tintColor;
  final double centerRefractPx;
  final double borderRefractPx;
  final double dispersion;
  final double blurPx;
  final double lightIntensity;
  final double ambientStrength;
  final bool highBrightness;

  const _RefractiveGlassSurface({
    required this.borderRadius,
    required this.tintColor,
    required this.centerRefractPx,
    required this.borderRefractPx,
    required this.dispersion,
    required this.blurPx,
    required this.lightIntensity,
    required this.ambientStrength,
    required this.highBrightness,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRefractiveGlassSurface(
        borderRadius: borderRadius,
        tintColor: tintColor,
        centerRefractPx: centerRefractPx,
        borderRefractPx: borderRefractPx,
        dispersion: dispersion,
        blurPx: blurPx,
        lightIntensity: lightIntensity,
        ambientStrength: ambientStrength,
        highBrightness: highBrightness,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRefractiveGlassSurface renderObject,
  ) {
    renderObject
      ..borderRadius = borderRadius
      ..tintColor = tintColor
      ..centerRefractPx = centerRefractPx
      ..borderRefractPx = borderRefractPx
      ..dispersion = dispersion
      ..blurPx = blurPx
      ..lightIntensity = lightIntensity
      ..ambientStrength = ambientStrength
      ..highBrightness = highBrightness;
  }
}

class _RenderRefractiveGlassSurface extends RenderProxyBox {
  _RenderRefractiveGlassSurface({
    required BorderRadius borderRadius,
    required Color tintColor,
    required double centerRefractPx,
    required double borderRefractPx,
    required double dispersion,
    required double blurPx,
    required double lightIntensity,
    required double ambientStrength,
    required bool highBrightness,
  })  : _borderRadius = borderRadius,
        _tintColor = tintColor,
        _centerRefractPx = centerRefractPx,
        _borderRefractPx = borderRefractPx,
        _dispersion = dispersion,
        _blurPx = blurPx,
        _lightIntensity = lightIntensity,
        _ambientStrength = ambientStrength,
        _highBrightness = highBrightness;

  BorderRadius _borderRadius;
  set borderRadius(BorderRadius v) {
    if (_borderRadius == v) return;
    _borderRadius = v;
    markNeedsPaint();
  }

  Color _tintColor;
  set tintColor(Color v) {
    if (_tintColor == v) return;
    _tintColor = v;
    markNeedsPaint();
  }

  double _centerRefractPx;
  set centerRefractPx(double v) {
    if (_centerRefractPx == v) return;
    _centerRefractPx = v;
    markNeedsPaint();
  }

  double _borderRefractPx;
  set borderRefractPx(double v) {
    if (_borderRefractPx == v) return;
    _borderRefractPx = v;
    markNeedsPaint();
  }

  double _dispersion;
  set dispersion(double v) {
    if (_dispersion == v) return;
    _dispersion = v;
    markNeedsPaint();
  }

  double _blurPx;
  set blurPx(double v) {
    if (_blurPx == v) return;
    _blurPx = v;
    markNeedsPaint();
  }

  double _lightIntensity;
  set lightIntensity(double v) {
    if (_lightIntensity == v) return;
    _lightIntensity = v;
    markNeedsPaint();
  }

  double _ambientStrength;
  set ambientStrength(double v) {
    if (_ambientStrength == v) return;
    _ambientStrength = v;
    markNeedsPaint();
  }

  bool _highBrightness;
  set highBrightness(bool v) {
    if (_highBrightness == v) return;
    _highBrightness = v;
    markNeedsPaint();
  }

  ui.FragmentShader? _shader;

  @override
  bool get isRepaintBoundary => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    GlassBackdropRegistry.instance.frameNotifier.addListener(_onBackdropChanged);
  }

  @override
  void detach() {
    GlassBackdropRegistry.instance.frameNotifier.removeListener(_onBackdropChanged);
    _shader?.dispose();
    _shader = null;
    super.detach();
  }

  void _onBackdropChanged() {
    if (attached) markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!hasSize || size.isEmpty) return;

    final frame = GlassBackdropRegistry.instance.frameNotifier.value;
    final program = GlassBackdropRegistry.instance.program;

    if (frame != null &&
        program != null &&
        frame.hostBox.attached &&
        frame.hostBox.hasSize) {
      Offset originInHost;
      try {
        // Handles Overlay dialogs & nested layouts via root global coordinate delta cleanly.
        final hostGlobal = frame.hostBox.localToGlobal(Offset.zero);
        final myGlobal = localToGlobal(Offset.zero);
        originInHost = myGlobal - hostGlobal;
      } catch (_) {
        originInHost = Offset.zero;
      }

      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, frame.logicalSize.width)
        ..setFloat(1, frame.logicalSize.height)
        ..setFloat(2, originInHost.dx)
        ..setFloat(3, originInHost.dy)
        ..setFloat(4, size.width)
        ..setFloat(5, size.height)
        ..setFloat(6, _tintColor.r)
        ..setFloat(7, _tintColor.g)
        ..setFloat(8, _tintColor.b)
        ..setFloat(9, _tintColor.a)
        ..setFloat(10, _borderRadius.topLeft.x.clamp(6.0, 999.0))
        ..setFloat(11, _centerRefractPx)
        ..setFloat(12, _borderRefractPx)
        ..setFloat(13, _dispersion)
        ..setFloat(14, _blurPx)
        ..setFloat(15, _lightIntensity)
        ..setFloat(16, _ambientStrength)
        ..setFloat(17, _highBrightness ? 1.0 : 0.0)
        ..setImageSampler(0, frame.image);

      context.canvas.drawRect(offset & size, Paint()..shader = shader);
      super.paint(context, offset);
      return;
    }

    // Fallback during Frame 0 before texture capture completes or in headless tests:
    final rrect = _borderRadius.toRRect(offset & size);
    context.canvas.drawRRect(rrect, Paint()..color = _tintColor);
    super.paint(context, offset);
  }
}

class LiquidGlassScope extends InheritedWidget {
  final bool hasParentBlur;

  const LiquidGlassScope({
    super.key,
    required this.hasParentBlur,
    required super.child,
  });

  static bool of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>();
    return scope?.hasParentBlur ?? false;
  }

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) =>
      oldWidget.hasParentBlur != hasParentBlur;
}

// ====================================================================
// 3. CLEAN SEMANTIC / MICRO-HAIRLINE RIM PAINTER (NO WHITE/BLUE LINES)
// ====================================================================

class LiquidGlassRimPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final Color? accentColor;
  final Color edgeColor;
  final Color topHighlightColor;
  final double borderWidth;
  final bool isPressed;
  final bool highBrightness;

  LiquidGlassRimPainter({
    required this.borderRadius,
    this.accentColor,
    this.edgeColor = const Color(0x24FFFFFF),
    this.topHighlightColor = const Color(0x45FFFFFF),
    this.borderWidth = 1.25,
    this.isPressed = false,
    this.highBrightness = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);

    if (accentColor != null) {
      final semanticPaint = Paint()
        ..color = accentColor!.withOpacity(isPressed ? 0.92 : 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth.clamp(1.25, 2.0);
      canvas.drawRRect(rrect.deflate(borderWidth / 2), semanticPaint);
      return;
    }

    // Ultra-subtle neutral micro-hairline only when no optical shader accent is active
    final subtleEdge = Paint()
      ..color = highBrightness
          ? const Color(0x140F172A)
          : const Color(0x16FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;
    canvas.drawRRect(rrect.deflate(0.4), subtleEdge);
  }

  @override
  bool shouldRepaint(LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.edgeColor != edgeColor ||
      oldDelegate.topHighlightColor != topHighlightColor ||
      oldDelegate.borderWidth != borderWidth ||
      oldDelegate.isPressed != isPressed ||
      oldDelegate.highBrightness != highBrightness;
}

// ====================================================================
// 4. APPLE OPTICAL LIQUID GLASS LENS & SURFACE (liquid_glass_renderer)
// ====================================================================

class LiquidGlassLens extends StatelessWidget {
  final Widget child;
  final LiquidGlassVariant variant;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final Color? tintColor;
  final Color? accentColor;
  final double? customBlur;
  final double borderWidth;
  final List<BoxShadow>? boxShadow;
  final bool isPressed;
  final Clip clipBehavior;
  final AlignmentGeometry? alignment;
  final bool useGroupedLayer;

  const LiquidGlassLens({
    super.key,
    required this.child,
    this.variant = LiquidGlassVariant.frostedSheet,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.tintColor,
    this.accentColor,
    this.customBlur,
    this.borderWidth = 1.25,
    this.boxShadow,
    this.isPressed = false,
    this.clipBehavior = Clip.antiAlias,
    this.alignment,
    this.useGroupedLayer = false,
  });

  double _resolveBlur() {
    if (customBlur != null) {
      // Keep optical clarity crisp even when callers pass legacy blur sigmas.
      return customBlur! > 4.0
          ? (variant == LiquidGlassVariant.crystalOrb
              ? RivSweepTheme.blurOrb
              : RivSweepTheme.blurPanel)
          : customBlur!;
    }
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return RivSweepTheme.blurOrb;
      case LiquidGlassVariant.frostedSheet:
        return RivSweepTheme.blurPanel;
      case LiquidGlassVariant.recessedWell:
        return 0.0;
    }
  }

  Color _resolveTint(RivSweepPalette p) {
    if (tintColor != null) return tintColor!;
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return p.highBrightness ? const Color(0x38FFFFFF) : const Color(0x14FFFFFF);
      case LiquidGlassVariant.frostedSheet:
        return p.panelSurface;
      case LiquidGlassVariant.recessedWell:
        return p.cardSurface;
    }
  }

  BorderRadius _resolveRadius() {
    if (borderRadius != null) return borderRadius!;
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return RivSweepTheme.borderPill;
      case LiquidGlassVariant.frostedSheet:
        return RivSweepTheme.borderPanel;
      case LiquidGlassVariant.recessedWell:
        return RivSweepTheme.borderCard;
    }
  }

  LiquidShape _resolveLiquidShape(BorderRadius effectiveRadius) {
    final r = effectiveRadius.topLeft.x;
    if (r >= 90 && width != null && height != null && (width! - height!).abs() < 2.0) {
      return const LiquidOval();
    }
    return LiquidRoundedSuperellipse(borderRadius: r.clamp(6.0, 999.0));
  }

  static LiquidGlassSettings buildOpticalSettings(
    RivSweepPalette p, {
    required LiquidGlassVariant variant,
    required Color glassTint,
    double? blur,
    bool isPressed = false,
  }) {
    final isOrb = variant == LiquidGlassVariant.crystalOrb;
    return LiquidGlassSettings(
      visibility: 1.0,
      glassColor: glassTint,
      blur: blur ?? (isOrb ? (p.highBrightness ? 0.6 : 0.35) : (p.highBrightness ? 1.4 : 0.9)),
      thickness: isOrb ? 26.0 : 32.0,
      refractiveIndex: isOrb ? 1.66 : 1.58,
      chromaticAberration: isOrb ? 0.08 : 0.06,
      saturation: p.highBrightness ? 1.28 : 1.42,
      lightAngle: math.pi * 0.25,
      lightIntensity: isPressed ? 0.96 : (isOrb ? 0.92 : 0.86),
      ambientStrength: p.highBrightness ? 0.38 : 0.34,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (width == 0 || height == 0) {
      return SizedBox(width: width, height: height, child: child);
    }

    final p = RivSweepTheme.of(context);
    final effectiveRadius = _resolveRadius();
    final blurSigma = _resolveBlur();
    final hasParentBlur = LiquidGlassScope.of(context);
    final applyOpticalGlass =
        !hasParentBlur && variant != LiquidGlassVariant.recessedWell;

    final baseTint = _resolveTint(p);
    final effectiveShadow = variant == LiquidGlassVariant.recessedWell
        ? const <BoxShadow>[]
        : (boxShadow ?? LiquidGlassTheme.ambientShadow);

    Widget innerContent = Container(
      alignment: alignment ?? (height != null ? Alignment.center : null),
      padding: padding,
      child: child,
    );

    if (applyOpticalGlass) {
      final isOrb = variant == LiquidGlassVariant.crystalOrb;
      final bool isUnitTest = Platform.environment.containsKey('FLUTTER_TEST');

      Widget rendered;
      if (!isUnitTest) {
        // Real cross-platform GLSL optical shader with noticeable center lens refraction
        // and stronger border/corner meniscus refraction (>3x center).
        rendered = ClipRRect(
          borderRadius: effectiveRadius,
          clipBehavior: clipBehavior,
          child: GlassGlowLayer(
            child: _RefractiveGlassSurface(
              borderRadius: effectiveRadius,
              tintColor: baseTint,
              centerRefractPx: isOrb ? 8.5 : 13.0,
              borderRefractPx: isOrb ? 36.0 : 40.0,
              dispersion: isOrb ? 0.09 : 0.07,
              blurPx: isOrb
                  ? (p.highBrightness ? 0.6 : 0.25)
                  : (p.highBrightness ? 1.0 : 0.55),
              lightIntensity: isPressed ? 0.60 : (isOrb ? 0.48 : 0.42),
              ambientStrength: p.highBrightness ? 0.22 : 0.16,
              highBrightness: p.highBrightness,
              child: innerContent,
            ),
          ),
        );
      } else {
        final settings = buildOpticalSettings(
          p,
          variant: variant,
          glassTint: baseTint,
          blur: blurSigma,
          isPressed: isPressed,
        );
        final shape = _resolveLiquidShape(effectiveRadius);
        rendered = useGroupedLayer
            ? LiquidGlass.grouped(
                shape: shape,
                glassContainsChild: false,
                clipBehavior: clipBehavior,
                child: innerContent,
              )
            : LiquidGlass.withOwnLayer(
                settings: settings,
                shape: shape,
                glassContainsChild: false,
                clipBehavior: clipBehavior,
                child: innerContent,
              );
      }

      if (accentColor != null) {
        rendered = CustomPaint(
          foregroundPainter: LiquidGlassRimPainter(
            borderRadius: effectiveRadius,
            accentColor: accentColor,
            edgeColor: p.rimLightEdge,
            topHighlightColor: p.rimTopHighlight,
            borderWidth: borderWidth,
            isPressed: isPressed,
            highBrightness: p.highBrightness,
          ),
          child: rendered,
        );
      }

      return LiquidGlassScope(
        hasParentBlur: true,
        child: Container(
          width: width,
          height: height,
          margin: margin,
          decoration: BoxDecoration(
            borderRadius: effectiveRadius,
            boxShadow: effectiveShadow,
          ),
          child: rendered,
        ),
      );
    }

    // Inner recessed wells & controls inside an existing LiquidGlass layer:
    // clean translucent fill + optional semantic border + interactive touch glow, zero double-blur.
    final nestedBorder = accentColor != null
        ? accentColor!.withOpacity(isPressed ? 0.90 : 0.75)
        : (p.highBrightness ? const Color(0x140F172A) : const Color(0x12FFFFFF));

    return LiquidGlassScope(
      hasParentBlur: hasParentBlur,
      child: Container(
        width: width,
        height: height,
        margin: margin,
        decoration: BoxDecoration(
          borderRadius: effectiveRadius,
          boxShadow: effectiveShadow,
        ),
        child: ClipRRect(
          borderRadius: effectiveRadius,
          clipBehavior: clipBehavior,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: baseTint,
              borderRadius: effectiveRadius,
              border: Border.all(
                color: nestedBorder,
                width: accentColor != null ? borderWidth.clamp(1.2, 1.8) : 0.75,
              ),
            ),
            child: innerContent,
          ),
        ),
      ),
    );
  }
}

/// Unified alias matching existing codebase references cleanly
class LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final LiquidGlassKind kind;
  final double blur;
  final Color? tintColor;
  final bool isLightMode;
  final double borderWidth;
  final Gradient? customBorderGradient;
  final Color? customSolidBorder;
  final List<BoxShadow>? boxShadow;
  final Clip clipBehavior;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.kind = LiquidGlassKind.outerPanel,
    this.blur = 1.6,
    this.tintColor,
    this.isLightMode = false,
    this.borderWidth = 1.1,
    this.customBorderGradient,
    this.customSolidBorder,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ??
        (kind == LiquidGlassKind.capsule
            ? LiquidGlassTheme.radiusCapsule
            : (kind == LiquidGlassKind.card
                ? LiquidGlassTheme.radiusInnerCard
                : LiquidGlassTheme.radiusOuterPanel));

    final variant = kind == LiquidGlassKind.capsule
        ? LiquidGlassVariant.crystalOrb
        : LiquidGlassVariant.frostedSheet;

    return LiquidGlassLens(
      variant: variant,
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      borderRadius: radius,
      tintColor: tintColor,
      accentColor: customSolidBorder,
      customBlur: blur,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}

class LiquidGlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius borderRadius;
  final double blur;
  final Color? backgroundColor;
  final double borderWidth;
  final double rimOpacity;
  final Color? customBorderColor;
  final List<BoxShadow>? boxShadow;
  final Clip clipBehavior;
  final LiquidGlassVariant variant;

  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.blur = 1.6,
    this.backgroundColor,
    this.borderWidth = 1.1,
    this.rimOpacity = 0.24,
    this.customBorderColor,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
    this.variant = LiquidGlassVariant.frostedSheet,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassLens(
      variant: variant,
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      borderRadius: borderRadius,
      customBlur: blur,
      tintColor: backgroundColor,
      accentColor: customBorderColor,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}

// ====================================================================
// 5. WATER-DROPLET BUTTON & CIRCULAR ORB (140ms 0.96 SPRING)
// ====================================================================

class LiquidGlassButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? activeColor;
  final bool isSelected;
  final bool isDisabled;
  final String? tooltip;
  final bool useGroupedLayer;

  const LiquidGlassButton({
    super.key,
    required this.child,
    this.onTap,
    this.width,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.backgroundColor,
    this.borderColor,
    this.activeColor,
    this.isSelected = false,
    this.isDisabled = false,
    this.tooltip,
    this.useGroupedLayer = false,
  });

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton> {
  bool _isPressed = false;
  bool _isHovered = false;

  void _handleTapDown(TapDownDetails details) {
    if (widget.isDisabled || widget.onTap == null) return;
    HapticFeedback.lightImpact();
    setState(() => _isPressed = true);
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.isDisabled || widget.onTap == null) return;
    setState(() => _isPressed = false);
  }

  void _handleTapCancel() {
    if (widget.isDisabled || widget.onTap == null) return;
    setState(() => _isPressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bool active = !widget.isDisabled && widget.onTap != null;
    // T0.5: Zero hover or pressed effect when disabled
    final scale = (!active || disableAnim || !_isPressed) ? 1.0 : 0.97;

    final hasParentBlur = LiquidGlassScope.of(context);
    Color? tint;
    if (!active) {
      tint = p.cardSurface;
    } else if (widget.isSelected && widget.activeColor != null) {
      tint = widget.activeColor!.withOpacity(p.highBrightness ? 0.16 : 0.24);
    } else if (widget.backgroundColor != null) {
      tint = widget.backgroundColor!;
    } else if (hasParentBlur) {
      tint = _isHovered ? p.raisedSurface : p.cardSurface;
    } else {
      tint = _isHovered
          ? (p.highBrightness ? const Color(0x55FFFFFF) : const Color(0x28FFFFFF))
          : null;
    }

    Color? accent = active ? widget.borderColor : null;
    if (active && widget.isSelected && widget.activeColor != null) {
      accent = widget.activeColor;
    }

    final resolvedPadding = widget.height != null &&
            widget.padding == const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
        : widget.padding;

    final innerChild = active
        ? GlassGlow(
            glowColor: (accent ?? Colors.white).withOpacity(0.24),
            child: widget.child,
          )
        : widget.child;

    Widget content = Opacity(
      opacity: active ? 1.0 : RivSweepTheme.disabledOpacity,
      child: AnimatedScale(
        scale: scale,
        duration: RivSweepTheme.fastDuration,
        curve: RivSweepTheme.easeOut,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: widget.height ?? 36.0,
          ),
          child: LiquidGlassLens(
            variant: LiquidGlassVariant.crystalOrb,
            width: widget.width,
            alignment: Alignment.center,
            borderRadius: widget.borderRadius,
            padding: resolvedPadding,
            tintColor: tint,
            accentColor: accent,
            isPressed: active && _isPressed,
            useGroupedLayer: widget.useGroupedLayer,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: p.scrollShadow,
                      blurRadius: _isPressed ? 4 : (_isHovered ? 14 : 10),
                      offset: Offset(0, _isPressed ? 1 : 3),
                    ),
                  ]
                : const <BoxShadow>[],
            child: innerChild,
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }

    return MouseRegion(
      onEnter: active ? (_) => setState(() => _isHovered = true) : null,
      onExit: active ? (_) => setState(() => _isHovered = false) : null,
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        onTap: active ? widget.onTap : null,
        behavior: HitTestBehavior.opaque,
        child: content,
      ),
    );
  }
}

/// Circular 48dp Outdoor Glass Orb Button (H8)
class LiquidGlassOrb extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double size;
  final Color? accentColor;
  final bool isSelected;
  final bool isDisabled;
  final String? tooltip;
  final String? semanticLabel;
  final bool useGroupedLayer;

  const LiquidGlassOrb({
    super.key,
    required this.child,
    this.onTap,
    this.size = 48.0,
    this.accentColor,
    this.isSelected = false,
    this.isDisabled = false,
    this.tooltip,
    this.semanticLabel,
    this.useGroupedLayer = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final resolvedAccent = accentColor ?? p.infoBlue;
    Widget orb = LiquidGlassButton(
      width: size,
      height: size,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(size / 2),
      activeColor: resolvedAccent,
      borderColor: isSelected ? resolvedAccent : null,
      isSelected: isSelected,
      isDisabled: isDisabled,
      tooltip: tooltip,
      useGroupedLayer: useGroupedLayer,
      onTap: isDisabled ? null : onTap,
      child: Center(child: child),
    );
    if (semanticLabel != null || tooltip != null) {
      orb = Semantics(
        button: true,
        label: semanticLabel ?? tooltip,
        child: orb,
      );
    }
    return orb;
  }
}

// ====================================================================
// 6. WATER-DROPLET SLIDER (CUSTOM RECESSED TRACK + 3D GLASS THUMB)
// ====================================================================

class LiquidGlassSlider extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final Color activeColor;
  final bool isDisabled;

  const LiquidGlassSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.onChanged,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
    this.isDisabled = false,
  });

  @override
  State<LiquidGlassSlider> createState() => _LiquidGlassSliderState();
}

class _LiquidGlassSliderState extends State<LiquidGlassSlider> {
  bool _isDragging = false;

  void _updateFromLocalX(double localX, double width) {
    if (widget.isDisabled || widget.onChanged == null) return;
    if (width <= 0) return;
    double t = (localX / width).clamp(0.0, 1.0);
    if (widget.divisions != null && widget.divisions! > 0) {
      t = (t * widget.divisions!).round() / widget.divisions!;
    }
    final newVal = widget.min + t * (widget.max - widget.min);
    if ((newVal - widget.value).abs() > 1e-6) {
      widget.onChanged!(newVal.clamp(widget.min, widget.max));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final span = (widget.max - widget.min).abs() < 1e-6 ? 1.0 : (widget.max - widget.min);
    final fraction = ((widget.value - widget.min) / span).clamp(0.0, 1.0);
    final disabled = widget.isDisabled || widget.onChanged == null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth.isFinite ? constraints.maxWidth : 200.0;
        const thumbSize = 22.0;
        final usableWidth = (trackWidth - thumbSize).clamp(1.0, trackWidth);
        final thumbLeft = fraction * usableWidth;

        return Opacity(
          opacity: disabled ? RivSweepTheme.disabledOpacity : 1.0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: disabled
                ? null
                : (d) {
                    HapticFeedback.selectionClick();
                    _updateFromLocalX(d.localPosition.dx - thumbSize / 2, usableWidth);
                  },
            onHorizontalDragStart: disabled
                ? null
                : (d) {
                    HapticFeedback.lightImpact();
                    setState(() => _isDragging = true);
                    _updateFromLocalX(d.localPosition.dx - thumbSize / 2, usableWidth);
                  },
            onHorizontalDragUpdate: disabled
                ? null
                : (d) {
                    _updateFromLocalX(d.localPosition.dx - thumbSize / 2, usableWidth);
                  },
            onHorizontalDragEnd: (_) => setState(() => _isDragging = false),
            onHorizontalDragCancel: () => setState(() => _isDragging = false),
            child: SizedBox(
              height: 36,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Track (grey neutral with zero fill when disabled — T0.5, D1)
                  Container(
                    height: 8,
                    width: trackWidth,
                    decoration: BoxDecoration(
                      color: disabled ? p.disabledTrack : p.raisedSurface,
                      borderRadius: RivSweepTheme.borderPill,
                      border: Border.all(color: p.rimLightEdge, width: 1.0),
                    ),
                  ),
                  if (!disabled)
                    Container(
                      height: 8,
                      width: (thumbLeft + thumbSize / 2).clamp(8.0, trackWidth),
                      decoration: BoxDecoration(
                        color: widget.activeColor,
                        borderRadius: RivSweepTheme.borderPill,
                      ),
                    ),
                  Positioned(
                    left: thumbLeft,
                    child: AnimatedScale(
                      scale: (!disabled && _isDragging) ? 1.12 : 1.0,
                      duration: RivSweepTheme.fastDuration,
                      curve: RivSweepTheme.easeOut,
                      child: Container(
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: disabled ? p.disabledThumb : p.textPrimary,
                          border: Border.all(
                            color: disabled ? p.rimLightEdge : widget.activeColor,
                            width: 1.5,
                          ),
                          boxShadow: disabled
                              ? const <BoxShadow>[]
                              : [
                                  BoxShadow(
                                    color: p.scrollShadow,
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ====================================================================
// 7. WATER-DROPLET SWITCH (RECESSED TRACK + SLIDING GLASS DROPLET KNOB)
// ====================================================================

class LiquidGlassSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color activeColor;
  final bool isDisabled;

  const LiquidGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final showOn = value && !isDisabled;
    return GestureDetector(
      onTap: isDisabled
          ? null
          : () {
              HapticFeedback.lightImpact();
              onChanged(!value);
            },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: RivSweepTheme.regularDuration,
        curve: RivSweepTheme.easeOut,
        width: 52,
        height: 28,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: RivSweepTheme.borderPill,
          color: showOn ? activeColor.withOpacity(0.28) : p.raisedSurface,
          border: Border.all(
            color: showOn ? activeColor : p.rimLightEdge,
            width: 1.0,
          ),
        ),
        child: AnimatedAlign(
          duration: RivSweepTheme.regularDuration,
          curve: RivSweepTheme.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDisabled
                  ? p.disabledThumb
                  : (showOn ? activeColor : p.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

/// Helper row for switch toggles inside `recessedWell` groups
class LiquidGlassSwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final IconData? leadingIcon;
  final bool isDisabled;

  const LiquidGlassSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
    this.leadingIcon,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final disabled = isDisabled || onChanged == null;
    return Opacity(
      opacity: disabled ? RivSweepTheme.disabledOpacity : 1.0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: RivSweepTheme.space4),
        child: Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(
                leadingIcon,
                size: 18,
                color: (!disabled && value) ? activeColor : p.textMuted,
              ),
              const SizedBox(width: RivSweepTheme.space8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: p.body.copyWith(fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: p.secondary,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                ],
              ),
            ),
            const SizedBox(width: RivSweepTheme.space12),
            LiquidGlassSwitch(
              value: value,
              onChanged: disabled ? (_) {} : onChanged!,
              activeColor: activeColor,
              isDisabled: disabled,
            ),
          ],
        ),
      ),
    );
  }
}

// ====================================================================
// 8. 220ms SPRING SLIDING LIQUID GLASS SEGMENTED CONTROL
// ====================================================================

class LiquidGlassSegmentedControl extends StatelessWidget {
  final int selectedIndex; // pass -1 when disconnected/unknown (D4)
  final List<String> items;
  final List<IconData>? icons;
  final ValueChanged<int> onSelect;
  final double height;
  final Color activeColor;
  final bool showCheckOnSelected;
  final bool isDisabled;

  const LiquidGlassSegmentedControl({
    super.key,
    required this.selectedIndex,
    required this.items,
    this.icons,
    required this.onSelect,
    this.height = 44.0,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
    this.showCheckOnSelected = false,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final count = items.length;
    if (count == 0) return const SizedBox.shrink();
    final hasSelection = selectedIndex >= 0 && selectedIndex < count;
    final safeIdx = hasSelection ? selectedIndex : 0;

    return Opacity(
      opacity: isDisabled ? RivSweepTheme.disabledOpacity : 1.0,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(RivSweepTheme.space4),
        decoration: BoxDecoration(
          color: p.cardSurface,
          borderRadius: RivSweepTheme.borderCard,
          border: Border.all(color: p.rimLightEdge, width: 1.0),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segWidth = constraints.maxWidth / count;
            return Stack(
              children: [
                if (hasSelection && !isDisabled)
                  AnimatedPositioned(
                    duration: RivSweepTheme.regularDuration,
                    curve: RivSweepTheme.easeOut,
                    left: safeIdx * segWidth,
                    top: 0,
                    bottom: 0,
                    width: segWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: activeColor.withOpacity(p.highBrightness ? 0.16 : 0.22),
                        borderRadius: RivSweepTheme.borderControl,
                        border: Border.all(color: activeColor, width: 1.4),
                      ),
                    ),
                  ),
                Row(
                  children: List.generate(count, (index) {
                    final isSelected = hasSelection && !isDisabled && safeIdx == index;
                    final hasIcon = icons != null && index < icons!.length;
                    final itemColor = isSelected ? activeColor : p.textSecondary;
                    return Expanded(
                      child: GestureDetector(
                        onTap: isDisabled
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                onSelect(index);
                              },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: RivSweepTheme.space4),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (hasIcon) ...[
                                    Icon(icons![index], size: 16, color: itemColor),
                                    const SizedBox(width: RivSweepTheme.space4),
                                  ],
                                  Text(
                                    items[index],
                                    maxLines: 1,
                                    style: p.pill.copyWith(
                                      fontSize: 12.5,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                      color: isSelected ? p.textPrimary : p.textSecondary,
                                    ),
                                  ),
                                  if (showCheckOnSelected && isSelected) ...[
                                    const SizedBox(width: RivSweepTheme.space4),
                                    Icon(Icons.check_circle_rounded, size: 14, color: activeColor),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Backward compatible alias
class LiquidGlassSegmentedBar extends StatelessWidget {
  final int selectedIndex;
  final List<String> items;
  final List<IconData> icons;
  final ValueChanged<int> onSelect;
  final double height;

  const LiquidGlassSegmentedBar({
    super.key,
    required this.selectedIndex,
    required this.items,
    required this.icons,
    required this.onSelect,
    this.height = 44.0,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSegmentedControl(
      selectedIndex: selectedIndex,
      items: items,
      icons: icons,
      onSelect: onSelect,
      height: height,
    );
  }
}

// ====================================================================
// 9. WATER-DROPLET TEXT FIELD, DROPDOWN & PROGRESS BAR
// ====================================================================

class LiquidGlassTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hintText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;
  final String? suffixText;
  final bool readOnly;

  const LiquidGlassTextField({
    super.key,
    this.controller,
    required this.label,
    this.hintText,
    this.obscureText = false,
    this.keyboardType,
    this.onChanged,
    this.trailing,
    this.suffixText,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    color: LiquidGlassTheme.textMuted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                EditableText(
                  controller: controller ?? TextEditingController(),
                  focusNode: FocusNode(),
                  readOnly: readOnly,
                  obscureText: obscureText,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  cursorColor: LiquidGlassTheme.accentCyanNav,
                  backgroundCursorColor: Colors.white24,
                ),
              ],
            ),
          ),
          if (suffixText != null) ...[
            const SizedBox(width: 6),
            Text(
              suffixText!,
              style: const TextStyle(
                color: LiquidGlassTheme.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 6),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Stateful safe version of LiquidGlassTextField so FocusNode persists across rebuilds
class LiquidGlassInput extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool obscureText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;
  final String? suffixText;
  final bool readOnly;
  final bool isDisabled;
  final bool technical;
  final String? helperText;
  final int? maxLength;

  const LiquidGlassInput({
    super.key,
    required this.controller,
    required this.label,
    this.obscureText = false,
    this.keyboardType,
    this.onChanged,
    this.trailing,
    this.suffixText,
    this.readOnly = false,
    this.isDisabled = false,
    this.technical = false,
    this.helperText,
    this.maxLength,
  });

  @override
  State<LiquidGlassInput> createState() => _LiquidGlassInputState();
}

class _LiquidGlassInputState extends State<LiquidGlassInput> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) {
        setState(() => _focused = _focusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final blocked = widget.readOnly || widget.isDisabled;
    return Opacity(
      opacity: widget.isDisabled ? RivSweepTheme.disabledOpacity : 1.0,
      child: GestureDetector(
        onTap: () {
          if (!blocked) _focusNode.requestFocus();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            LiquidGlassLens(
              variant: LiquidGlassVariant.recessedWell,
              borderRadius: RivSweepTheme.borderCard,
              accentColor: (!blocked && _focused) ? p.infoBlue : null,
              padding: const EdgeInsets.symmetric(
                horizontal: RivSweepTheme.space12,
                vertical: RivSweepTheme.space8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          style: p.headerLabel.copyWith(
                            color: (!blocked && _focused) ? p.infoBlue : p.textMuted,
                          ),
                        ),
                        const SizedBox(height: RivSweepTheme.space4),
                        EditableText(
                          controller: widget.controller,
                          focusNode: _focusNode,
                          readOnly: blocked,
                          obscureText: widget.obscureText,
                          keyboardType: widget.keyboardType,
                          inputFormatters: widget.maxLength != null
                              ? [LengthLimitingTextInputFormatter(widget.maxLength)]
                              : null,
                          onChanged: blocked ? null : widget.onChanged,
                          style: widget.technical
                              ? p.technical
                              : p.body.copyWith(fontWeight: FontWeight.w500),
                          cursorColor: p.infoBlue,
                          backgroundCursorColor: p.raisedSurface,
                        ),
                      ],
                    ),
                  ),
                  if (widget.suffixText != null) ...[
                    const SizedBox(width: RivSweepTheme.space8),
                    Text(widget.suffixText!, style: p.secondary),
                  ],
                  if (widget.trailing != null) ...[
                    const SizedBox(width: RivSweepTheme.space8),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
            if (widget.helperText != null) ...[
              const SizedBox(height: RivSweepTheme.space4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: RivSweepTheme.space4),
                child: Text(widget.helperText!, style: p.secondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Custom Water-Droplet Glass Dropdown (zero raw Material DropdownButton)
class LiquidGlassDropdown<T> extends StatelessWidget {
  final T? value;
  final List<T> items;
  final String Function(T item) labelBuilder;
  final ValueChanged<T>? onChanged;
  final String placeholder;
  final bool disabled;

  const LiquidGlassDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelBuilder,
    this.onChanged,
    this.placeholder = 'Select option...',
    this.disabled = false,
  });

  Future<void> _openGlassPicker(BuildContext context) async {
    if (disabled || items.isEmpty || onChanged == null) return;
    final selected = await showLiquidGlassDialog<T>(
      context: context,
      maxWidth: 420,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.list_rounded, size: 18, color: LiquidGlassTheme.accentCyanNav),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'SELECT OPTION',
                  style: LiquidGlassTheme.sectionHeader,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LiquidGlassOrb(
                size: 32,
                onTap: () => Navigator.of(ctx).pop(),
                child: const Icon(Icons.close, size: 15, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, idx) {
                final item = items[idx];
                final isSelected = item == value;
                return LiquidGlassButton(
                  borderRadius: BorderRadius.circular(12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  isSelected: isSelected,
                  activeColor: LiquidGlassTheme.accentCyanNav,
                  onTap: () => Navigator.of(ctx).pop(item),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          labelBuilder(item),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isSelected)
                        const Icon(Icons.check_circle, size: 16, color: LiquidGlassTheme.accentCyanNav),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
    if (selected != null) {
      onChanged!(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = value != null ? labelBuilder(value as T) : placeholder;
    return LiquidGlassButton(
      isDisabled: disabled || items.isEmpty,
      onTap: () => _openGlassPicker(context),
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: value != null ? Colors.white : LiquidGlassTheme.textMuted,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.expand_more_rounded, size: 18, color: LiquidGlassTheme.accentCyanNav),
        ],
      ),
    );
  }
}

/// Water-Droplet Progress Bar
class LiquidGlassProgressBar extends StatelessWidget {
  final double? value; // null -> indeterminate pulse
  final double height;
  final Color activeColor;

  const LiquidGlassProgressBar({
    super.key,
    this.value,
    this.height = 6.0,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
  });

  @override
  Widget build(BuildContext context) {
    final double clamped = (value ?? 0.35).clamp(0.0, 1.0);
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(height),
        border: Border.all(color: Colors.white.withOpacity(0.14), width: 0.75),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: LiquidGlassTheme.regularMotion,
          curve: LiquidGlassTheme.springCurve,
          widthFactor: clamped,
          heightFactor: 1.0,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  activeColor.withOpacity(0.75),
                  activeColor,
                ],
              ),
              borderRadius: BorderRadius.circular(height),
              boxShadow: [
                BoxShadow(color: activeColor.withOpacity(0.45), blurRadius: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ====================================================================
// 10. FLOATING LIQUID GLASS TOAST (REPLACES ALL MATERIAL SNACKBARS)
// ====================================================================

class LiquidGlassToast {
  static OverlayEntry? _activeEntry;
  static Timer? _dismissTimer;

  static void show(
    BuildContext context,
    String message, {
    IconData icon = Icons.info_outline_rounded,
    Color accentColor = LiquidGlassTheme.accentCyanNav,
    Duration duration = const Duration(seconds: 3),
  }) {
    _dismissTimer?.cancel();
    _activeEntry?.remove();
    _activeEntry = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _LiquidGlassToastWidget(
        message: message,
        icon: icon,
        accentColor: accentColor,
        onDismiss: () {
          if (_activeEntry == entry) {
            _activeEntry?.remove();
            _activeEntry = null;
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(duration, () {
      if (_activeEntry == entry) {
        _activeEntry?.remove();
        _activeEntry = null;
      }
    });
  }
}

class _LiquidGlassToastWidget extends StatefulWidget {
  final String message;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onDismiss;

  const _LiquidGlassToastWidget({
    required this.message,
    required this.icon,
    required this.accentColor,
    required this.onDismiss,
  });

  @override
  State<_LiquidGlassToastWidget> createState() => _LiquidGlassToastWidgetState();
}

class _LiquidGlassToastWidgetState extends State<_LiquidGlassToastWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: LiquidGlassTheme.regularMotion,
    )..forward();
    _fade = CurvedAnimation(parent: _ctrl, curve: LiquidGlassTheme.springCurve);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: LiquidGlassTheme.springCurve));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final bottomInset = MediaQuery.maybeOf(context)?.padding.bottom ?? 16.0;
    return Positioned(
      left: 20,
      right: 20,
      bottom: bottomInset + 24,
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _fade,
              child: GestureDetector(
                onTap: widget.onDismiss,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: LiquidGlassLens(
                    variant: LiquidGlassVariant.frostedSheet,
                    borderRadius: RivSweepTheme.borderCard,
                    accentColor: widget.accentColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: RivSweepTheme.space16,
                      vertical: RivSweepTheme.space12,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(widget.icon, size: 18, color: widget.accentColor),
                        const SizedBox(width: RivSweepTheme.space12),
                        Flexible(
                          child: Text(
                            widget.message,
                            style: p.body.copyWith(fontWeight: FontWeight.w500),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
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
    );
  }
}

// ====================================================================
// 11. TRANSPARENT LIVE-MAP OVERLAY ROUTE & GLASS DIALOG HELPERS
// ====================================================================

/// Pushes a full-screen Liquid Glass overlay keeping the live map visible beneath.
Future<T?> pushLiquidGlassOverlayRoute<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      opaque: false,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      pageBuilder: (_, __, ___) => page,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, anim, __, child) {
        final curve = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curve),
            child: child,
          ),
        );
      },
    ),
  );
}

Future<T?> showLiquidGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 500.0,
  bool barrierDismissible = true,
  Color? accentColor,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withOpacity(0.55),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, anim, secondaryAnim) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Material(
              type: MaterialType.transparency,
              child: LiquidGlassLens(
                variant: LiquidGlassVariant.frostedSheet,
                borderRadius: BorderRadius.circular(24),
                accentColor: accentColor,
                padding: const EdgeInsets.all(20),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, secondaryAnim, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

// ====================================================================
// 12. HONEST TELEMETRY CAPSULE (TABULAR FIGURES)
// ====================================================================

class LiquidGlassTelemetryCapsule extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;
  final bool isAlert;
  final bool isUnknown;
  final double height;
  final VoidCallback? onTap;

  const LiquidGlassTelemetryCapsule({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accentColor = LiquidGlassTheme.accentRiverOlive,
    this.isAlert = false,
    this.isUnknown = false,
    this.height = 44.0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final effectiveCol = isAlert
        ? p.faultRed
        : (isUnknown ? p.neutralGrey : accentColor);
    final tint = isAlert ? p.faultRedFill : p.cardSurface;
    final valueColor = isAlert
        ? p.faultRedText
        : (isUnknown ? p.textMuted : p.textPrimary);

    Widget pill = Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(
        horizontal: RivSweepTheme.space12,
        vertical: RivSweepTheme.space4,
      ),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: RivSweepTheme.borderCard,
        border: Border.all(
          color: isAlert ? p.faultRed : p.rimLightEdge,
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: effectiveCol),
          const SizedBox(width: RivSweepTheme.space8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: p.headerLabel.copyWith(
                  color: isAlert ? p.faultRedText : p.textMuted,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: p.headerValue.copyWith(color: valueColor),
                  ),
                  if (isUnknown) ...[
                    const SizedBox(width: 5),
                    Text(
                      'No data',
                      style: p.headerLabel.copyWith(color: p.neutralGreyText),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap!();
        },
        child: pill,
      );
    }
    return pill;
  }
}

// ====================================================================
// 13. HOLD-TO-CONFIRM & DYNAMIC SAFETY ACTION PILLS (PART A5 / A6)
// ====================================================================

/// Water-Droplet Glass Hold-to-Confirm Button (~1.5s default hold) (Part A5).
class LiquidGlassHoldButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onConfirmed;
  final Duration holdDuration;
  final double? width;
  final double height;
  final BorderRadius borderRadius;
  final Color accentColor;
  final bool isDisabled;
  final String? tooltip;
  final EdgeInsetsGeometry padding;

  const LiquidGlassHoldButton({
    super.key,
    required this.child,
    required this.onConfirmed,
    this.holdDuration = const Duration(milliseconds: 1500),
    this.width,
    this.height = 44.0,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.accentColor = LiquidGlassTheme.accentAmberWarn,
    this.isDisabled = false,
    this.tooltip,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  @override
  State<LiquidGlassHoldButton> createState() => _LiquidGlassHoldButtonState();
}

class _LiquidGlassHoldButtonState extends State<LiquidGlassHoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_fired) {
          _fired = true;
          HapticFeedback.heavyImpact();
          widget.onConfirmed?.call();
          if (mounted) {
            _controller.reset();
          }
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _startHold() {
    if (widget.isDisabled || widget.onConfirmed == null) return;
    _fired = false;
    HapticFeedback.selectionClick();
    _controller.forward(from: 0.0);
  }

  void _cancelHold() {
    if (_controller.isAnimating || _controller.value > 0.0) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = !widget.isDisabled && widget.onConfirmed != null;

    Widget card = AnimatedOpacity(
      opacity: active ? 1.0 : 0.45,
      duration: LiquidGlassTheme.fastMotion,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.height),
        child: LiquidGlassLens(
          variant: LiquidGlassVariant.crystalOrb,
          width: widget.width,
          borderRadius: widget.borderRadius,
          padding: EdgeInsets.zero,
          accentColor: active ? widget.accentColor : Colors.white24,
          borderWidth: 1.6,
          tintColor: widget.accentColor.withOpacity(0.16),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (_, __) {
                    return FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _controller.value.clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: widget.accentColor.withOpacity(0.42),
                          borderRadius: widget.borderRadius,
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: widget.padding,
                child: widget.child,
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      card = Tooltip(message: widget.tooltip!, child: card);
    }

    return GestureDetector(
      onTapDown: active ? (_) => _startHold() : null,
      onTapUp: (_) => _cancelHold(),
      onTapCancel: _cancelHold,
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}

class DynamicStopStartPill extends StatelessWidget {
  final bool isStopped;
  final bool isPaused;
  final VoidCallback onTap;
  final bool compact;

  const DynamicStopStartPill({
    super.key,
    required this.isStopped,
    this.isPaused = false,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final String label = compact ? 'E-STOP' : 'E-STOP (all motors)';

    return Semantics(
      button: true,
      label: 'Emergency stop all motors',
      child: LiquidGlassButton(
        height: RivSweepTheme.minTouchTarget,
        tooltip: 'Emergency stop all propulsion and conveyor motors immediately',
        onTap: () {
          HapticFeedback.heavyImpact();
          onTap();
        },
        borderRadius: RivSweepTheme.borderCard,
        backgroundColor: p.faultRed,
        borderColor: p.faultRed,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? RivSweepTheme.space12 : RivSweepTheme.space16,
          vertical: RivSweepTheme.space8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emergency_share_rounded, size: 18, color: Colors.white),
            const SizedBox(width: RivSweepTheme.space8),
            Text(label, style: p.buttonDanger.copyWith(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

class DynamicRthPill extends StatelessWidget {
  final bool isRthActive;
  final VoidCallback onTap;
  final bool compact;
  final bool isDisabled;
  final String? disabledReason;

  const DynamicRthPill({
    super.key,
    required this.isRthActive,
    required this.onTap,
    this.compact = false,
    this.isDisabled = false,
    this.disabledReason,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final Color color = isDisabled
        ? p.neutralGrey
        : (isRthActive ? p.warnAmber : p.infoBlue);
    final IconData icon = isRthActive ? Icons.close_rounded : Icons.home_outlined;
    final String label = isRthActive ? 'Cancel RTH' : 'Return home';
    final String reason = disabledReason ?? 'Connect to the boat first';

    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: isDisabled ? p.textMuted : color),
        const SizedBox(width: RivSweepTheme.space8),
        Text(
          label,
          style: p.button.copyWith(
            color: isDisabled ? p.textMuted : p.textPrimary,
          ),
        ),
      ],
    );

    if (isDisabled) {
      return GestureDetector(
        onLongPress: () => LiquidGlassToast.show(
          context,
          reason,
          icon: Icons.info_outline_rounded,
          accentColor: p.neutralGrey,
        ),
        child: Tooltip(
          message: reason,
          child: LiquidGlassButton(
            height: RivSweepTheme.minTouchTarget,
            isDisabled: true,
            borderRadius: RivSweepTheme.borderCard,
            padding: const EdgeInsets.symmetric(
              horizontal: RivSweepTheme.space12,
              vertical: RivSweepTheme.space8,
            ),
            child: inner,
          ),
        ),
      );
    }

    if (isRthActive) {
      return LiquidGlassButton(
        height: RivSweepTheme.minTouchTarget,
        tooltip: 'Cancel active Return-to-Home',
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        borderRadius: RivSweepTheme.borderCard,
        backgroundColor: p.warnAmberFill,
        borderColor: p.warnAmber,
        padding: const EdgeInsets.symmetric(
          horizontal: RivSweepTheme.space12,
          vertical: RivSweepTheme.space8,
        ),
        child: inner,
      );
    }

    return LiquidGlassHoldButton(
      height: RivSweepTheme.minTouchTarget,
      accentColor: color,
      borderRadius: RivSweepTheme.borderCard,
      tooltip: 'Hold 1.5s to return RivSweep to home dock',
      padding: const EdgeInsets.symmetric(
        horizontal: RivSweepTheme.space12,
        vertical: RivSweepTheme.space8,
      ),
      onConfirmed: onTap,
      child: inner,
    );
  }
}
