import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

/// 100% Water-Droplet Apple Liquid Glass Virtual Joystick Orb.
class LiquidGlassJoystick extends StatefulWidget {
  final double size;
  final Function(double x, double y) onDirectionChanged;
  final VoidCallback? onReleased;
  final bool isDisabled;
  final String? disabledReason;

  const LiquidGlassJoystick({
    super.key,
    this.size = 156.0,
    required this.onDirectionChanged,
    this.onReleased,
    this.isDisabled = false,
    this.disabledReason,
  });

  @override
  State<LiquidGlassJoystick> createState() => _LiquidGlassJoystickState();
}

class _LiquidGlassJoystickState extends State<LiquidGlassJoystick> {
  Offset _knobPosition = Offset.zero;
  bool _isActive = false;
  double _lastNormX = 0.0;
  double _lastNormY = 0.0;
  Timer? _keepaliveTimer;

  @override
  void didUpdateWidget(covariant LiquidGlassJoystick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isDisabled && _isActive) {
      _resetPosition();
    }
  }

  @override
  void dispose() {
    _keepaliveTimer?.cancel();
    super.dispose();
  }

  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (_isActive && !widget.isDisabled) {
        widget.onDirectionChanged(_lastNormX, _lastNormY);
      } else {
        _keepaliveTimer?.cancel();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2.0;
    final knobRadius = widget.size * 0.22;
    final disabled = widget.isDisabled;
    final accent = disabled
        ? LiquidGlassTheme.textMuted
        : (_isActive
            ? LiquidGlassTheme.accentRiverOlive
            : LiquidGlassTheme.accentCyanNav);

    return GestureDetector(
      onPanStart: disabled
          ? null
          : (details) {
              HapticFeedback.lightImpact();
              setState(() => _isActive = true);
              _updatePosition(details.localPosition, radius);
              _startKeepalive();
            },
      onPanUpdate: disabled ? null : (details) => _updatePosition(details.localPosition, radius),
      onPanEnd: disabled ? null : (_) => _resetPosition(),
      onPanCancel: disabled ? null : () => _resetPosition(),
      child: Opacity(
        opacity: disabled ? 0.45 : 1.0,
        child: LiquidGlassLens(
          variant: LiquidGlassVariant.crystalOrb,
          width: widget.size,
          height: widget.size,
          borderRadius: BorderRadius.circular(radius),
          accentColor: disabled
              ? Colors.white24
              : (_isActive ? LiquidGlassTheme.accentRiverOlive : null),
          isPressed: _isActive && !disabled,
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
            if (disabled && widget.disabledReason != null)
                Positioned(
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0F172A),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      widget.disabledReason!,
                      style: const TextStyle(
                        color: LiquidGlassTheme.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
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

    _lastNormX = (clamped.dx / maxTravel).clamp(-1.0, 1.0);
    _lastNormY = (clamped.dy / maxTravel).clamp(-1.0, 1.0);
    widget.onDirectionChanged(_lastNormX, _lastNormY);
  }

  void _resetPosition() {
    _keepaliveTimer?.cancel();
    _lastNormX = 0.0;
    _lastNormY = 0.0;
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
