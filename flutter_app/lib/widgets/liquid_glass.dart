import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ====================================================================
// 1. APPLE LIQUID GLASS COLOR SYSTEM & TYPOGRAPHY TOKENS
// ====================================================================

class LiquidGlassTheme {
  // Surface Colors
  static const Color glassCanvasBg = Color(0xFF0B0E12);
  static const Color glassSurfacePrimary = Color(0xB814181D); // 72% obsidian
  static const Color glassSurfaceElevated = Color(0xC71E242C); // 78% elevated
  static const Color glassSurfaceLight = Color(0xCCEEF2F6); // Light map mode

  // Accent Colors
  static const Color accentRiverOlive = Color(0xFF7CE0A3);
  static const Color accentRiverOliveDark = Color(0xFF68B984);
  static const Color accentCyanNav = Color(0xFF38BDF8);
  static const Color accentAmberWarn = Color(0xFFFBBF24);
  static const Color accentCoralDanger = Color(0xFFF87171);

  // Text Colors
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Border & Rim Highlight
  static Color glassRimTop(double alpha) => Colors.white.withOpacity(alpha);
  static Color glassRimBottom(double alpha) => Colors.white.withOpacity(alpha * 0.2);

  // Typography Scale (SF-Pro Inspired with tabular numbers)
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
    color: textSecondary,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 14,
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
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: textPrimary,
  );

  static const TextStyle telemetryReadout = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
    color: textPrimary,
  );

  // Motion Curves
  static const Curve springCurve = Curves.easeOutCubic;
  static const Duration fastMotion = Duration(milliseconds: 140);
  static const Duration regularMotion = Duration(milliseconds: 200);
}

// ====================================================================
// 2. REUSABLE LIQUID GLASS CONTAINER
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
    this.blur = 22.0,
    this.backgroundColor,
    this.borderWidth = 1.0,
    this.rimOpacity = 0.24,
    this.customBorderColor,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveShadow = boxShadow ??
        [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ];

    final effectiveBg = backgroundColor ?? LiquidGlassTheme.glassSurfacePrimary;
    final bool enableBackdropBlur = !kIsWeb && !Platform.isWindows;

    final Widget glassContent = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: enableBackdropBlur ? effectiveBg : (backgroundColor ?? const Color(0xF2161A20)),
        borderRadius: borderRadius,
        border: customBorderColor != null
            ? Border.all(color: customBorderColor!, width: borderWidth)
            : Border.all(
                color: Colors.white.withOpacity(rimOpacity),
                width: borderWidth,
              ),
      ),
      child: child,
    );

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: effectiveShadow,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,
        child: enableBackdropBlur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: glassContent,
              )
            : glassContent,
      ),
    );
  }
}

// ====================================================================
// 3. INTERACTIVE LIQUID GLASS BUTTON / PILL (EMIL KOWALSKI CRAFT)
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
    final scale = (disableAnim || !_isPressed) ? 1.0 : 0.97;
    final rimOpacity = (_isHovered || _isPressed) ? 0.36 : (widget.isSelected ? 0.32 : 0.20);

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
      child: LiquidGlassContainer(
        width: widget.width,
        height: widget.height,
        borderRadius: widget.borderRadius,
        padding: widget.padding,
        backgroundColor: bg,
        customBorderColor: borderCol,
        rimOpacity: rimOpacity,
        blur: 16.0,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(_isPressed ? 0.15 : 0.28),
            blurRadius: _isPressed ? 8 : 16,
            offset: Offset(0, _isPressed ? 2 : 5),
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
// 4. APPLE-STYLE SLIDING SEGMENTED GLASS TAB BAR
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
        color: const Color(0xB80E1216),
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
                      ? Border.all(color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.6), width: 1.2)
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
// 5. HONEST TELEMETRY CAPSULE (TABULAR FIGURES)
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
// 6. DYNAMIC STATE-SYNCED ACTION PILLS (STOP <-> START & RTH)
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}
