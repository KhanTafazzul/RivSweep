import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ====================================================================
// 1. APPLE LIQUID GLASS COLOR SYSTEM & TYPOGRAPHY TOKENS
// ====================================================================

class LiquidGlassTheme {
  // Surface Colors (Authentic iOS / macOS Control Center)
  static const Color glassCanvasBg = Color(0xFF090D12);
  static const Color glassSmokedDark = Color(0x520E131B); // 32% cool slate-black (never warm brown)
  static const Color glassFrostedLight = Color(0x88F8FAFC); // 53% frosted white
  static const Color glassSurfacePrimary = Color(0x520E131B); // fallback base
  static const Color glassSurfaceElevated = Color(0x66161D26);

  // Unified Apple System Accent Colors
  static const Color accentRiverOlive = Color(0xFF30D158); // Apple vibrant green (Connected / Active / Cleaned)
  static const Color accentRiverOliveDark = Color(0xFF28B84D);
  static const Color accentCyanNav = Color(0xFF38BDF8); // Sky Cyan (Navigation / RTH / Home)
  static const Color accentAmberWarn = Color(0xFFFF9F0A); // Apple system amber (100m Limit / Anchor / Warning)
  static const Color accentCoralDanger = Color(0xFFFF453A); // Apple system red (Emergency STOP / Breach)

  // Text Colors
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textLightMode = Color(0xFF0F172A);

  // Apple Specular Top-Down Sheen Gradient
  static const LinearGradient glassSheenGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x29FFFFFF), // 16% White at top
      Color(0x0AFFFFFF), // 4% White
      Color(0x1F000000), // 12% Black at bottom
    ],
    stops: [0.0, 0.45, 1.0],
  );

  // Apple Prismatic Specular Rim Lighting Gradient (with sky-cyan refraction)
  static const LinearGradient specularRimGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x8CFFFFFF), // 55% White at top-left
      Color(0x387DD3FC), // Subtle sky-cyan edge refraction
      Color(0x47FFFFFF), // 28% White at bottom-right
    ],
  );

  // Concentric Squircle Radii (26px outer, 16px inner, 999px capsule)
  static const BorderRadius radiusOuterPanel = BorderRadius.all(Radius.circular(26));
  static const BorderRadius radiusInnerCard = BorderRadius.all(Radius.circular(16));
  static const BorderRadius radiusCapsule = BorderRadius.all(Radius.circular(999));

  // Soft Ambient Contact Shadow
  static List<BoxShadow> get ambientShadow => [
        const BoxShadow(
          color: Color(0x3D000000),
          blurRadius: 32.0,
          spreadRadius: 0.0,
          offset: Offset(0, 12),
        ),
        BoxShadow(
          color: Colors.white.withOpacity(0.05),
          blurRadius: 1.0,
          spreadRadius: 0.5,
        ),
      ];

  // Typography Scale with Tabular Figures
  static const TextStyle appTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: textPrimary,
  );

  static const TextStyle sectionHeader = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textSecondary,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    height: 1.35,
    color: textSecondary,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontSize: 13.0,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textPrimary,
  );

  static const TextStyle telemetryReadout = TextStyle(
    fontSize: 13.0,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textPrimary,
  );

  // Emil Kowalski Motion Tokens
  static const Curve springCurve = Curves.easeOutCubic;
  static const Duration fastMotion = Duration(milliseconds: 150);
  static const Duration regularMotion = Duration(milliseconds: 220);
}

// ====================================================================
// 2. LIQUID GLASS SCOPE (PREVENTS NESTED BACKDROP FILTER CRASHES)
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
// 3. GRADIENT BORDER PAINTER (SPECULAR RIM LIGHTING)
// ====================================================================

class _GradientBorderPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final Gradient gradient;
  final double borderWidth;

  _GradientBorderPainter({
    required this.borderRadius,
    required this.gradient,
    required this.borderWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || borderWidth <= 0) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(borderWidth / 2);
    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_GradientBorderPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.gradient != gradient ||
      oldDelegate.borderWidth != borderWidth;
}

// ====================================================================
// 4. AUTHENTIC APPLE LIQUID GLASS SURFACE
// ====================================================================

enum LiquidGlassKind {
  outerPanel, // 28px squircle
  card, // 18px squircle
  capsule, // 999px pill
}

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
    this.blur = 26.0,
    this.tintColor,
    this.isLightMode = false,
    this.borderWidth = 1.0,
    this.customBorderGradient,
    this.customSolidBorder,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  BorderRadius _resolveRadius() {
    if (borderRadius != null) return borderRadius!;
    switch (kind) {
      case LiquidGlassKind.outerPanel:
        return LiquidGlassTheme.radiusOuterPanel;
      case LiquidGlassKind.card:
        return LiquidGlassTheme.radiusInnerCard;
      case LiquidGlassKind.capsule:
        return LiquidGlassTheme.radiusCapsule;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = _resolveRadius();
    final effectiveShadow = boxShadow ?? LiquidGlassTheme.ambientShadow;

    // Detect if we are already inside a blurred surface to prevent nested blur stalls
    final hasParentBlur = LiquidGlassScope.of(context);
    final shouldApplyBlur = !hasParentBlur && blur > 0;

    // Glass tint + vertical sheen gradient
    final baseTint = tintColor ??
        (isLightMode ? LiquidGlassTheme.glassFrostedLight : LiquidGlassTheme.glassSmokedDark);

    final sheenGradient = isLightMode
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withOpacity(0.35),
              Colors.white.withOpacity(0.12),
            ],
          )
        : LiquidGlassTheme.glassSheenGradient;

    final effectiveBorderGradient = customBorderGradient ??
        (customSolidBorder == null ? LiquidGlassTheme.specularRimGradient : null);

    Widget surfaceContent = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: baseTint,
        gradient: sheenGradient,
        borderRadius: effectiveRadius,
      ),
      child: child,
    );

    if (customSolidBorder != null) {
      surfaceContent = Container(
        decoration: BoxDecoration(
          borderRadius: effectiveRadius,
          border: Border.all(color: customSolidBorder!, width: borderWidth),
        ),
        child: surfaceContent,
      );
    } else if (effectiveBorderGradient != null) {
      surfaceContent = CustomPaint(
        foregroundPainter: _GradientBorderPainter(
          borderRadius: effectiveRadius,
          gradient: effectiveBorderGradient,
          borderWidth: borderWidth,
        ),
        child: surfaceContent,
      );
    }

    Widget glassStack;
    if (shouldApplyBlur) {
      glassStack = ClipRRect(
        borderRadius: effectiveRadius,
        clipBehavior: clipBehavior,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: surfaceContent,
        ),
      );
    } else {
      glassStack = ClipRRect(
        borderRadius: effectiveRadius,
        clipBehavior: clipBehavior,
        child: surfaceContent,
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
        child: glassStack,
      ),
    );
  }
}

// ====================================================================
// 5. BACKWARD-COMPATIBLE LIQUID GLASS CONTAINER
// ====================================================================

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

  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blur = 28.0,
    this.backgroundColor,
    this.borderWidth = 1.0,
    this.rimOpacity = 0.24,
    this.customBorderColor,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSurface(
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      borderRadius: borderRadius,
      blur: blur,
      tintColor: backgroundColor,
      borderWidth: borderWidth,
      customSolidBorder: customBorderColor,
      boxShadow: boxShadow,
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}

// ====================================================================
// 6. INTERACTIVE LIQUID GLASS BUTTON / PILL (EMIL KOWALSKI CRAFT)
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
    // Emil Kowalski physics: 0.97 scale on press, 150ms spring curve
    final scale = (disableAnim || !_isPressed) ? 1.0 : 0.97;

    Color bg;
    if (widget.isSelected && widget.activeColor != null) {
      bg = widget.activeColor!.withOpacity(0.24);
    } else {
      bg = widget.backgroundColor ?? LiquidGlassTheme.glassSurfaceElevated;
    }

    Color? borderCol = widget.borderColor;
    if (widget.isSelected && widget.activeColor != null) {
      borderCol = widget.activeColor;
    }

    Widget content = AnimatedScale(
      scale: scale,
      duration: LiquidGlassTheme.fastMotion,
      curve: LiquidGlassTheme.springCurve,
      child: LiquidGlassSurface(
        width: widget.width,
        height: widget.height,
        borderRadius: widget.borderRadius,
        padding: widget.padding,
        tintColor: bg,
        customSolidBorder: borderCol,
        blur: 16.0,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(_isPressed ? 0.12 : (_isHovered ? 0.35 : 0.25)),
            blurRadius: _isPressed ? 6 : (_isHovered ? 20 : 14),
            offset: Offset(0, _isPressed ? 1 : 4),
          ),
        ],
        child: widget.child,
      ),
    );

    if (widget.tooltip != null) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: widget.isDisabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        onTap: widget.isDisabled ? null : widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      ),
    );
  }
}

// ====================================================================
// 7. APPLE-STYLE SLIDING SEGMENTED GLASS TAB BAR
// ====================================================================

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
    this.height = 46.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x3312171F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.12),
          width: 1.0,
        ),
      ),
      child: Row(
        children: List.generate(items.length, (index) {
          final isSelected = selectedIndex == index;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                onSelect(index);
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: LiquidGlassTheme.regularMotion,
                curve: LiquidGlassTheme.springCurve,
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF1E2822) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: isSelected
                      ? Border.all(color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.7), width: 1.2)
                      : null,
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icons[index],
                        size: 16,
                        color: isSelected
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          items[index],
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                            letterSpacing: 0.6,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isSelected
                                ? Colors.white
                                : LiquidGlassTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ====================================================================
// 8. HONEST TELEMETRY CAPSULE (TABULAR FIGURES)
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
    final bg = isAlert
        ? const Color(0xC7381515)
        : LiquidGlassTheme.glassSurfaceElevated;

    Widget pill = Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAlert ? LiquidGlassTheme.accentCoralDanger : Colors.white.withOpacity(0.14),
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
                  letterSpacing: 0.6,
                  color: isAlert ? const Color(0xFFFCA5A5) : LiquidGlassTheme.textMuted,
                ),
              ),
              Text(
                value,
                style: LiquidGlassTheme.telemetryReadout.copyWith(
                  fontSize: 11.5,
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
// 9. DYNAMIC STATE-SYNCED ACTION PILLS (STOP <-> START & RTH)
// ====================================================================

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
    final Color color = isStopped ? const Color(0xFF22C55E) : LiquidGlassTheme.accentCoralDanger;
    final IconData icon = isStopped ? Icons.play_arrow_rounded : Icons.stop_rounded;
    final String label = isStopped ? (isPaused ? 'RESUME' : 'START') : 'STOP';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: LiquidGlassButton(
        onTap: () {
          HapticFeedback.heavyImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
        backgroundColor: color.withOpacity(0.22),
        borderColor: color,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 14,
          vertical: compact ? 5 : 8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 14 : 18, color: color),
            SizedBox(width: compact ? 3 : 5),
            Text(
              label,
              style: TextStyle(
                fontSize: compact ? 10.5 : 12.5,
                fontWeight: FontWeight.w900,
                color: color,
                letterSpacing: 0.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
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

  const DynamicRthPill({
    super.key,
    required this.isRthActive,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = isRthActive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentCyanNav;
    final IconData icon = isRthActive ? Icons.close_rounded : Icons.home_outlined;
    final String label = isRthActive ? (compact ? 'CANCEL' : 'CANCEL RTH') : 'RTH';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: LiquidGlassButton(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
        backgroundColor: color.withOpacity(isRthActive ? 0.28 : 0.20),
        borderColor: color,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 14,
          vertical: compact ? 5 : 8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 13 : 16, color: color),
            SizedBox(width: compact ? 3 : 5),
            Text(
              label,
              style: TextStyle(
                fontSize: compact ? 10 : 12,
                fontWeight: FontWeight.bold,
                color: color,
                letterSpacing: 0.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
