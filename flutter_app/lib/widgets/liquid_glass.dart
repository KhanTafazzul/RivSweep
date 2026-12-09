import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  // Deep Midnight River Backdrop & Clear Water-Droplet Glass Tints
  static const Color glassCanvasBg = Color(0xFF060B12);
  static const Color glassBackdropGlow = Color(0xFF0D1F2D);
  static const Color glassSmokedDark = Color(0x160A131F); // ~8.5% ultra-clear crystal tint
  static const Color glassCrystalOrb = Color(0x1CFFFFFF); // 11% crisp water-droplet white
  static const Color glassRecessedWell = Color(0x0BFFFFFF); // 4.3% clear recessed lens
  static const Color glassFrostedLight = Color(0x88F8FAFC);
  static const Color glassSurfacePrimary = Color(0x160A131F);
  static const Color glassSurfaceElevated = Color(0x28FFFFFF);

  // Unified Apple System Accent Colors
  static const Color accentRiverOlive = Color(0xFF30D158); // Connected / Active / Cleaned
  static const Color accentRiverOliveDark = Color(0xFF28B84D);
  static const Color accentCyanNav = Color(0xFF38BDF8); // Sky Cyan (Navigation / RTH / Home)
  static const Color accentAmberWarn = Color(0xFFFF9F0A); // System Amber (100m Limit / Anchor / Warning)
  static const Color accentCoralDanger = Color(0xFFFF453A); // System Red (Emergency STOP / Breach)
  static const Color accentDemoPurple = Color(0xFFBF5AF2); // Demo preview purple

  // Text Colors (Sunlit High-Contrast tuned — Part G5)
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFFE2E8F0);
  static const Color textMuted = Color(0xFFB6C3D4);
  static const Color textLightMode = Color(0xFF0F172A);

  // Crisp Text Shadows for Legibility Over Translucent Water/Tiles
  static const List<Shadow> glassTextShadow = [
    Shadow(color: Color(0xAA000000), blurRadius: 4, offset: Offset(0, 1)),
  ];

  // Glossy Wet Specular Sheen Gradient (zero dark muddiness)
  static const LinearGradient glassSheenGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x40FFFFFF), // crisp wet top-left catchlight
      Color(0x14FFFFFF), // luminous crystal mid-plane
      Color(0x05FFFFFF), // crystal clear center-right
      Color(0x1CFFFFFF), // subtle bottom-right caustic bounce
    ],
    stops: [0.0, 0.34, 0.68, 1.0],
  );

  // Prismatic Specular Rim Gradient
  static const LinearGradient specularRimGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xE8FFFFFF), // 91% white specular top-left arc
      Color(0x667DD3FC), // luminous sky-cyan refraction bounce
      Color(0xA6FFFFFF), // 65% white bottom-right caustic bounce
    ],
    stops: [0.0, 0.5, 1.0],
  );

  // Concentric Squircle Radii
  static const BorderRadius radiusOuterPanel = BorderRadius.all(Radius.circular(26));
  static const BorderRadius radiusInnerCard = BorderRadius.all(Radius.circular(16));
  static const BorderRadius radiusCapsule = BorderRadius.all(Radius.circular(999));

  // Soft Ambient Contact Shadow
  static List<BoxShadow> get ambientShadow => [
        const BoxShadow(
          color: Color(0x48000000),
          blurRadius: 28.0,
          spreadRadius: 0.0,
          offset: Offset(0, 10),
        ),
        BoxShadow(
          color: Colors.white.withOpacity(0.06),
          blurRadius: 1.5,
          spreadRadius: 0.3,
        ),
      ];

  // Typography Scale (Tabular Figures for all numbers)
  static const TextStyle appTitle = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: textPrimary,
    shadows: glassTextShadow,
  );

  static const TextStyle sectionHeader = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textSecondary,
    shadows: glassTextShadow,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 13.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: textPrimary,
    shadows: glassTextShadow,
  );

  static const TextStyle body = TextStyle(
    fontSize: 12.0,
    fontWeight: FontWeight.w400,
    height: 1.35,
    color: textSecondary,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textPrimary,
    shadows: glassTextShadow,
  );

  static const TextStyle telemetryReadout = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textPrimary,
    shadows: glassTextShadow,
  );

  // Emil Kowalski Spring Motion Tokens
  static const Curve springCurve = Curves.easeOutCubic;
  static const Duration fastMotion = Duration(milliseconds: 140);
  static const Duration regularMotion = Duration(milliseconds: 220);
}

// ====================================================================
// 2. LIQUID GLASS SCOPE (PREVENTS NESTED BACKDROP FILTER STALLS)
// ====================================================================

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
// 3. 4-LAYER WATER-DROPLET OPTICAL RIM PAINTER
// ====================================================================

class LiquidGlassRimPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final Color? accentColor;
  final double borderWidth;
  final bool isPressed;

  LiquidGlassRimPainter({
    required this.borderRadius,
    this.accentColor,
    this.borderWidth = 1.1,
    this.isPressed = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);

    // Layer 1: 0.75px Subtle Outer Contrast Hairline (keeps clear glass distinct over bright map tiles)
    final outerHairline = Paint()
      ..color = Colors.black.withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;
    canvas.drawRRect(rrect.deflate(0.35), outerHairline);

    // Layer 2 & 3: Glossy Top-Left Specular Arc + Bottom-Right Caustic Bounce
    final topLeftOpacity = isPressed ? 0.96 : 0.90;
    final bottomRightColor = accentColor != null
        ? Color.lerp(Colors.white.withOpacity(0.68), accentColor!, 0.48)!
        : const Color(0xA8FFFFFF);

    final rimGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withOpacity(topLeftOpacity),
        accentColor?.withOpacity(0.62) ?? const Color(0x667DD3FC),
        bottomRightColor,
      ],
      stops: const [0.0, 0.45, 1.0],
    );

    final rimPaint = Paint()
      ..shader = rimGradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;
    canvas.drawRRect(rrect.deflate(borderWidth / 2 + 0.35), rimPaint);

    // Layer 4: Tight Edge Top-Edge Wet Catchlight (stays cleanly on the perimeter)
    final innerRect = rrect.deflate(1.0);
    if (innerRect.width > 4 && innerRect.height > 4) {
      final innerHighlight = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withOpacity(isPressed ? 0.50 : 0.34),
            Colors.transparent,
          ],
          stops: const [0.0, 0.28],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75;
      canvas.drawRRect(innerRect, innerHighlight);
    }
  }

  @override
  bool shouldRepaint(LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.borderWidth != borderWidth ||
      oldDelegate.isPressed != isPressed;
}

// ====================================================================
// 4. WATER-DROPLET LIQUID GLASS LENS & SURFACE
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
    this.borderWidth = 1.1,
    this.boxShadow,
    this.isPressed = false,
    this.clipBehavior = Clip.antiAlias,
    this.alignment,
  });

  double _resolveBlur() {
    if (customBlur != null) return customBlur!;
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return 6.0;
      case LiquidGlassVariant.frostedSheet:
        return 12.0;
      case LiquidGlassVariant.recessedWell:
        return 0.0;
    }
  }

  Color _resolveTint() {
    if (tintColor != null) return tintColor!;
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return LiquidGlassTheme.glassCrystalOrb;
      case LiquidGlassVariant.frostedSheet:
        return LiquidGlassTheme.glassSmokedDark;
      case LiquidGlassVariant.recessedWell:
        return LiquidGlassTheme.glassRecessedWell;
    }
  }

  BorderRadius _resolveRadius() {
    if (borderRadius != null) return borderRadius!;
    switch (variant) {
      case LiquidGlassVariant.crystalOrb:
        return LiquidGlassTheme.radiusCapsule;
      case LiquidGlassVariant.frostedSheet:
        return LiquidGlassTheme.radiusOuterPanel;
      case LiquidGlassVariant.recessedWell:
        return LiquidGlassTheme.radiusInnerCard;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = _resolveRadius();
    final blurSigma = _resolveBlur();
    final hasParentBlur = LiquidGlassScope.of(context);
    final shouldApplyBlur =
        !hasParentBlur && blurSigma > 0 && variant != LiquidGlassVariant.recessedWell;

    final baseTint = _resolveTint();
    final effectiveShadow = variant == LiquidGlassVariant.recessedWell
        ? <BoxShadow>[]
        : (boxShadow ?? LiquidGlassTheme.ambientShadow);

    final sheenGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: variant == LiquidGlassVariant.recessedWell
          ? [
              Colors.white.withOpacity(0.10),
              Colors.white.withOpacity(0.02),
              Colors.white.withOpacity(0.06),
            ]
          : [
              Colors.white.withOpacity(isPressed ? 0.34 : 0.25),
              Colors.white.withOpacity(0.08),
              Colors.white.withOpacity(0.02),
              Colors.white.withOpacity(0.10),
            ],
      stops: variant == LiquidGlassVariant.recessedWell
          ? const [0.0, 0.55, 1.0]
          : const [0.0, 0.34, 0.72, 1.0],
    );

    Widget content = Container(
      alignment: alignment ?? (height != null ? Alignment.center : null),
      padding: padding,
      decoration: BoxDecoration(
        color: baseTint,
        gradient: sheenGradient,
        borderRadius: effectiveRadius,
      ),
      child: child,
    );

    content = CustomPaint(
      foregroundPainter: LiquidGlassRimPainter(
        borderRadius: effectiveRadius,
        accentColor: accentColor,
        borderWidth: variant == LiquidGlassVariant.recessedWell ? 0.9 : borderWidth,
        isPressed: isPressed,
      ),
      child: content,
    );

    Widget lensWidget = ClipRRect(
      borderRadius: effectiveRadius,
      clipBehavior: clipBehavior,
      child: shouldApplyBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: content,
            )
          : content,
    );

    return LiquidGlassScope(
      hasParentBlur: hasParentBlur || shouldApplyBlur,
      child: Container(
        width: width,
        height: height,
        margin: margin,
        decoration: BoxDecoration(
          borderRadius: effectiveRadius,
          boxShadow: effectiveShadow,
        ),
        child: lensWidget,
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
    this.blur = 15.0,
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
    this.blur = 15.0,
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
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bool active = !widget.isDisabled && widget.onTap != null;
    final scale = (disableAnim || !_isPressed) ? 1.0 : 0.96;

    Color tint;
    if (widget.isSelected && widget.activeColor != null) {
      tint = widget.activeColor!.withOpacity(0.24);
    } else if (widget.backgroundColor != null) {
      tint = widget.backgroundColor!;
    } else {
      tint = _isHovered
          ? Colors.white.withOpacity(0.14)
          : LiquidGlassTheme.glassCrystalOrb;
    }

    Color? accent = widget.borderColor;
    if (widget.isSelected && widget.activeColor != null) {
      accent = widget.activeColor;
    }

    final resolvedPadding = widget.height != null &&
            widget.padding == const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
        : widget.padding;

    Widget content = AnimatedOpacity(
      opacity: active ? 1.0 : 0.45,
      duration: LiquidGlassTheme.fastMotion,
      child: AnimatedScale(
        scale: scale,
        duration: LiquidGlassTheme.fastMotion,
        curve: LiquidGlassTheme.springCurve,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: widget.height ?? 34.0,
          ),
          child: LiquidGlassLens(
            variant: LiquidGlassVariant.crystalOrb,
            width: widget.width,
            alignment: Alignment.center,
            borderRadius: widget.borderRadius,
            padding: resolvedPadding,
            tintColor: tint,
            accentColor: accent,
            isPressed: _isPressed,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(_isPressed ? 0.14 : (_isHovered ? 0.34 : 0.24)),
                blurRadius: _isPressed ? 5 : (_isHovered ? 18 : 12),
                offset: Offset(0, _isPressed ? 1 : 4),
              ),
            ],
            child: widget.child,
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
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

/// Circular 46x46 Water-Droplet Glass Orb Button
class LiquidGlassOrb extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double size;
  final Color? accentColor;
  final bool isSelected;
  final String? tooltip;

  const LiquidGlassOrb({
    super.key,
    required this.child,
    this.onTap,
    this.size = 46.0,
    this.accentColor,
    this.isSelected = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassButton(
      width: size,
      height: size,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(size / 2),
      activeColor: accentColor ?? LiquidGlassTheme.accentCyanNav,
      borderColor: isSelected ? accentColor : accentColor?.withOpacity(0.55),
      isSelected: isSelected,
      tooltip: tooltip,
      onTap: onTap,
      child: Center(child: child),
    );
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
          opacity: disabled ? 0.42 : 1.0,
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
              height: 32,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Recessed Crystal Track
                  Container(
                    height: 7,
                  width: trackWidth,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.14), width: 0.8),
                  ),
                ),
                // Glowing Active Fill
                Container(
                  height: 7,
                  width: (thumbLeft + thumbSize / 2).clamp(6.0, trackWidth),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        widget.activeColor.withOpacity(0.75),
                        widget.activeColor,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: widget.activeColor.withOpacity(0.42),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                // 3D Water-Droplet Glass Thumb
                Positioned(
                  left: thumbLeft,
                  child: AnimatedScale(
                    scale: _isDragging ? 1.14 : 1.0,
                    duration: LiquidGlassTheme.fastMotion,
                    curve: LiquidGlassTheme.springCurve,
                    child: Container(
                      width: thumbSize,
                      height: thumbSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.35, -0.35),
                          radius: 0.9,
                          colors: [
                            Colors.white.withOpacity(0.95),
                            Colors.white.withOpacity(0.45),
                            widget.activeColor.withOpacity(0.40),
                          ],
                        ),
                        border: Border.all(color: Colors.white.withOpacity(0.9), width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: widget.activeColor.withOpacity(0.35),
                            blurRadius: 8,
                          ),
                          const BoxShadow(
                            color: Colors.black54,
                            blurRadius: 6,
                            offset: Offset(0, 2),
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

  const LiquidGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor = LiquidGlassTheme.accentRiverOlive,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onChanged(!value);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: LiquidGlassTheme.regularMotion,
        curve: LiquidGlassTheme.springCurve,
        width: 50,
        height: 28,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: value ? activeColor.withOpacity(0.28) : Colors.white.withOpacity(0.08),
          border: Border.all(
            color: value ? activeColor.withOpacity(0.85) : Colors.white.withOpacity(0.24),
            width: 1.1,
          ),
          boxShadow: value
              ? [BoxShadow(color: activeColor.withOpacity(0.28), blurRadius: 8)]
              : null,
        ),
        child: AnimatedAlign(
          duration: LiquidGlassTheme.regularMotion,
          curve: LiquidGlassTheme.springCurve,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.96),
                  value ? activeColor.withOpacity(0.55) : Colors.white.withOpacity(0.45),
                ],
              ),
              border: Border.all(color: Colors.white.withOpacity(0.9), width: 1.0),
              boxShadow: const [
                BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 1.5)),
              ],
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
    final disabled = isDisabled || onChanged == null;
    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(
                leadingIcon,
                size: 16,
                color: value ? activeColor : LiquidGlassTheme.textMuted,
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: LiquidGlassTheme.body.copyWith(fontSize: 10.8),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            LiquidGlassSwitch(
              value: value,
              onChanged: disabled ? (_) {} : onChanged!,
              activeColor: activeColor,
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
  final int selectedIndex;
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
    final count = items.length;
    if (count == 0) return const SizedBox.shrink();
    final safeIdx = selectedIndex.clamp(0, count - 1);

    return Opacity(
      opacity: isDisabled ? 0.45 : 1.0,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(3.5),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.18), width: 1.0),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segWidth = constraints.maxWidth / count;
            return Stack(
              children: [
                // Sliding Spring Glass Thumb
                AnimatedPositioned(
                  duration: LiquidGlassTheme.regularMotion,
                  curve: LiquidGlassTheme.springCurve,
                  left: safeIdx * segWidth,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: Container(
                    margin: const EdgeInsets.all(1.0),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          activeColor.withOpacity(0.36),
                          Colors.white.withOpacity(0.18),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: activeColor, width: 1.9),
                      boxShadow: [
                        BoxShadow(color: activeColor.withOpacity(0.28), blurRadius: 8),
                      ],
                    ),
                  ),
                ),
                // Interactive Segment Labels
                Row(
                  children: List.generate(count, (index) {
                    final isSelected = safeIdx == index;
                    final hasIcon = icons != null && index < icons!.length;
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
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (hasIcon) ...[
                                    Icon(
                                      icons![index],
                                      size: 14,
                                      color: isSelected ? activeColor : LiquidGlassTheme.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    items[index],
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 11.0,
                                      height: 1.1,
                                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                      letterSpacing: 0.35,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                      color: isSelected ? Colors.white : LiquidGlassTheme.textSecondary,
                                      shadows: LiquidGlassTheme.glassTextShadow,
                                    ),
                                  ),
                                  if (showCheckOnSelected && isSelected) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 13,
                                      color: activeColor,
                                    ),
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
    return GestureDetector(
      onTap: () {
        if (!widget.readOnly) _focusNode.requestFocus();
      },
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.recessedWell,
        borderRadius: BorderRadius.circular(12),
        accentColor: _focused ? LiquidGlassTheme.accentCyanNav : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.label.toUpperCase(),
                    style: TextStyle(
                      color: _focused ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 3),
                  EditableText(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    readOnly: widget.readOnly,
                    obscureText: widget.obscureText,
                    keyboardType: widget.keyboardType,
                    onChanged: widget.onChanged,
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
            if (widget.suffixText != null) ...[
              const SizedBox(width: 6),
              Text(
                widget.suffixText!,
                style: const TextStyle(
                  color: LiquidGlassTheme.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            if (widget.trailing != null) ...[
              const SizedBox(width: 6),
              widget.trailing!,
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
                    borderRadius: BorderRadius.circular(18),
                    accentColor: widget.accentColor,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(widget.icon, size: 18, color: widget.accentColor),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            widget.message,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                              shadows: LiquidGlassTheme.glassTextShadow,
                            ),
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
  final double height;
  final VoidCallback? onTap;

  const LiquidGlassTelemetryCapsule({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accentColor = LiquidGlassTheme.accentRiverOlive,
    this.isAlert = false,
    this.height = 38.0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveCol = isAlert ? LiquidGlassTheme.accentCoralDanger : accentColor;
    final tint = isAlert
        ? LiquidGlassTheme.accentCoralDanger.withOpacity(0.24)
        : LiquidGlassTheme.glassRecessedWell;

    Widget pill = Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAlert ? LiquidGlassTheme.accentCoralDanger : Colors.white.withOpacity(0.28),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: effectiveCol),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.toUpperCase(),
                style: LiquidGlassTheme.sectionHeader.copyWith(
                  fontSize: 7.5,
                  height: 1.1,
                  letterSpacing: 0.6,
                  color: isAlert ? const Color(0xFFFCA5A5) : LiquidGlassTheme.textMuted,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: LiquidGlassTheme.telemetryReadout.copyWith(
                  fontSize: 11.2,
                  height: 1.1,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isAlert ? LiquidGlassTheme.accentCoralDanger : Colors.white,
                ),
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
    const Color color = LiquidGlassTheme.accentCoralDanger;
    const String label = 'E-STOP (all motors)';

    return LiquidGlassButton(
      height: compact ? 34 : 38,
      tooltip: 'Emergency stop all propulsion and conveyor motors immediately',
      onTap: () {
        HapticFeedback.heavyImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(compact ? 11 : 999),
      backgroundColor: color.withOpacity(isStopped ? 0.34 : 0.24),
      borderColor: color,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 14,
        vertical: compact ? 4 : 5,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emergency_share_rounded, size: compact ? 14 : 17, color: color),
          SizedBox(width: compact ? 3 : 5),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 9.8 : 11.5,
              fontWeight: FontWeight.w900,
              color: color,
              letterSpacing: 0.4,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: LiquidGlassTheme.glassTextShadow,
            ),
          ),
        ],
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
    final Color color =
        isRthActive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCyanNav;
    final IconData icon = isRthActive ? Icons.close_rounded : Icons.home_outlined;
    final String label = isRthActive
        ? (compact ? 'CANCEL' : 'CANCEL RTH')
        : (compact ? 'HOLD RTH' : 'HOLD RTH (1.5s)');

    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: compact ? 14 : 16, color: color),
        SizedBox(width: compact ? 3 : 5),
        Text(
          label,
          style: TextStyle(
            fontSize: compact ? 10 : 11.5,
            fontWeight: FontWeight.bold,
            color: color,
            letterSpacing: 0.4,
            fontFeatures: const [FontFeature.tabularFigures()],
            shadows: LiquidGlassTheme.glassTextShadow,
          ),
        ),
      ],
    );

    if (isRthActive) {
      return LiquidGlassButton(
        height: compact ? 34 : 38,
        isDisabled: isDisabled,
        tooltip: isDisabled ? (disabledReason ?? 'Not connected') : 'Cancel active Return-to-Home',
        onTap: isDisabled
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onTap();
              },
        borderRadius: BorderRadius.circular(compact ? 11 : 999),
        backgroundColor: color.withOpacity(0.28),
        borderColor: color,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 4 : 5,
        ),
        child: inner,
      );
    }

    return LiquidGlassHoldButton(
      height: compact ? 34 : 38,
      isDisabled: isDisabled,
      accentColor: color,
      borderRadius: BorderRadius.circular(compact ? 11 : 999),
      tooltip: isDisabled
          ? (disabledReason ?? 'Not connected')
          : 'Hold 1.5s to return RivSweep to Home dock',
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 4 : 5,
      ),
      onConfirmed: isDisabled ? null : onTap,
      child: inner,
    );
  }
}
