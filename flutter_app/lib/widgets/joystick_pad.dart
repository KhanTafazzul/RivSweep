import 'package:flutter/material.dart';

class VirtualClaymorphicJoystick extends StatefulWidget {
  final double size;
  final Function(double x, double y) onDirectionChanged;
  final VoidCallback? onReleased;

  const VirtualClaymorphicJoystick({
    super.key,
    this.size = 150.0,
    required this.onDirectionChanged,
    this.onReleased,
  });

  @override
  State<VirtualClaymorphicJoystick> createState() => _VirtualClaymorphicJoystickState();
}

class _VirtualClaymorphicJoystickState extends State<VirtualClaymorphicJoystick> {
  Offset _knobPosition = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2.0;
    final knobRadius = widget.size * 0.22;

    return GestureDetector(
      onPanStart: (details) => _updatePosition(details.localPosition, radius),
      onPanUpdate: (details) => _updatePosition(details.localPosition, radius),
      onPanEnd: (details) => _resetPosition(),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF14171A),
          border: Border.all(color: const Color(0xFF252B32), width: 2),
          boxShadow: [
            // Soft claymorphic inset & drop shadows
            BoxShadow(
              color: Colors.black.withOpacity(0.6),
              offset: const Offset(4, 4),
              blurRadius: 8,
            ),
            BoxShadow(
              color: const Color(0xFF252B32).withOpacity(0.3),
              offset: const Offset(-2, -2),
              blurRadius: 6,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Center crosshair lines
            Container(
              width: 1,
              height: widget.size * 0.7,
              color: const Color(0xFF252B32),
            ),
            Container(
              width: widget.size * 0.7,
              height: 1,
              color: const Color(0xFF252B32),
            ),
            // Tactile Joystick Knob
            Transform.translate(
              offset: _knobPosition,
              child: Container(
                width: knobRadius * 2,
                height: knobRadius * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(
                    colors: [Color(0xFF2D353D), Color(0xFF181C20)],
                    center: Alignment(-0.2, -0.2),
                  ),
                  border: Border.all(color: const Color(0xFF7FA688), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.5),
                      offset: const Offset(2, 3),
                      blurRadius: 5,
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF7FA688),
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
    final maxTravel = maxRadius * 0.75;

    Offset clamped;
    if (distance > maxTravel) {
      clamped = Offset.fromDirection(delta.direction, maxTravel);
    } else {
      clamped = delta;
    }

    setState(() {
      _knobPosition = clamped;
    });

    // Normalize to -1.0 .. 1.0
    final normX = (clamped.dx / maxTravel).clamp(-1.0, 1.0);
    final normY = (clamped.dy / maxTravel).clamp(-1.0, 1.0);

    widget.onDirectionChanged(normX, normY);
  }

  void _resetPosition() {
    setState(() {
      _knobPosition = Offset.zero;
    });
    widget.onDirectionChanged(0.0, 0.0);
    widget.onReleased?.call();
  }
}
