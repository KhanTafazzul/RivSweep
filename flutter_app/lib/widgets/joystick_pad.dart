import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

/// 100% Water-Droplet Apple Liquid Glass Virtual Joystick Orb.
class LiquidGlassJoystick extends StatefulWidget {
  final double size;
  final Function(double x, double y) onDirectionChanged;
  final VoidCallback? onReleased;

  const LiquidGlassJoystick({
    super.key,
    this.size = 156.0,
    required this.onDirectionChanged,
    this.onReleased,
  });

  @override
  State<LiquidGlassJoystick> createState() => _LiquidGlassJoystickState();
}

class _LiquidGlassJoystickState extends State<LiquidGlassJoystick> {
  Offset _knobPosition = Offset.zero;
  bool _isActive = false;

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2.0;
    final knobRadius = widget.size * 0.22;
    final accent = _isActive
        ? LiquidGlassTheme.accentRiverOlive
        : LiquidGlassTheme.accentCyanNav;

    return GestureDetector(
      onPanStart: (details) {
        HapticFeedback.lightImpact();
        setState(() => _isActive = true);
        _updatePosition(details.localPosition, radius);
      },
      onPanUpdate: (details) => _updatePosition(details.localPosition, radius),
      onPanEnd: (_) => _resetPosition(),
      onPanCancel: () => _resetPosition(),
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.crystalOrb,
        width: widget.size,
        height: widget.size,
        borderRadius: BorderRadius.circular(radius),
        accentColor: _isActive ? LiquidGlassTheme.accentRiverOlive : null,
        isPressed: _isActive,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Inner concentric water-ring reticle
            Container(
              width: widget.size * 0.62,
              height: widget.size * 0.62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.14),
                  width: 0.9,
                ),
              ),
            ),

            // Subtle glass crosshair axes
            Container(
              width: 1.0,
              height: widget.size * 0.72,
              color: Colors.white.withOpacity(0.15),
            ),
            Container(
              width: widget.size * 0.72,
              height: 1.0,
              color: Colors.white.withOpacity(0.15),
            ),

            // 3D Water-Droplet Glass Thumb Orb
            Transform.translate(
              offset: _knobPosition,
              child: AnimatedContainer(
                duration: _isActive ? Duration.zero : LiquidGlassTheme.fastMotion,
                curve: LiquidGlassTheme.springCurve,
                width: knobRadius * 2,
                height: knobRadius * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.32, -0.32),
                    radius: 0.95,
                    colors: [
                      Colors.white.withOpacity(0.92),
                      Colors.white.withOpacity(0.32),
                      accent.withOpacity(0.35),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.88),
                    width: 1.3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withOpacity(_isActive ? 0.55 : 0.28),
                      blurRadius: _isActive ? 14 : 8,
                    ),
                    const BoxShadow(
                      color: Colors.black54,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                      boxShadow: [
                        BoxShadow(color: accent.withOpacity(0.7), blurRadius: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _updatePosition(Offset localPos, double maxRadius) {
    final center = Offset(maxRadius, maxRadius);
    final delta = localPos - center;
    final distance = delta.distance;
    final maxTravel = maxRadius * 0.72;

    final Offset clamped = distance > maxTravel
        ? Offset.fromDirection(delta.direction, maxTravel)
        : delta;

    setState(() {
      _knobPosition = clamped;
    });

    final normX = (clamped.dx / maxTravel).clamp(-1.0, 1.0);
    final normY = (clamped.dy / maxTravel).clamp(-1.0, 1.0);
    widget.onDirectionChanged(normX, normY);
  }

  void _resetPosition() {
    setState(() {
      _knobPosition = Offset.zero;
      _isActive = false;
    });
    widget.onDirectionChanged(0.0, 0.0);
    widget.onReleased?.call();
  }
}

/// Compatibility alias so existing references resolve seamlessly to LiquidGlassJoystick.
typedef VirtualClaymorphicJoystick = LiquidGlassJoystick;
