import 'dart:math';
import 'package:flutter/material.dart';
import '../services/compass_heading_service.dart';
import '../theme/rivsweep_theme.dart';

// ====================================================================
// 1. TOP-DOWN RIVSWEEP CATAMARAN MAP MARKER & HEADING STICK (PARTS B3, D3-D7)
// ====================================================================

class CatamaranMapMarker extends StatefulWidget {
  final double yaw;
  final String mode;
  final int conveyorState; // 1 = FWD, -1 = REV, 0 = STOP
  final bool headlights;
  final int leftPwm;
  final int rightPwm;
  final double speed;
  final bool hasLiveFeed;
  final double size;
  final bool showRadarCone;
  final HeadingSolution? headingSolution;
  final String lastSeenAgeText;

  const CatamaranMapMarker({
    super.key,
    required this.yaw,
    this.mode = 'MANUAL',
    this.conveyorState = 0,
    this.headlights = false,
    this.leftPwm = 0,
    this.rightPwm = 0,
    this.speed = 0.0,
    this.hasLiveFeed = true,
    this.size = 56.0,
    this.showRadarCone = true,
    this.headingSolution,
    this.lastSeenAgeText = 'unknown',
  });

  @override
  State<CatamaranMapMarker> createState() => _CatamaranMapMarkerState();
}

class _CatamaranMapMarkerState extends State<CatamaranMapMarker>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  double _smoothYaw = 0.0;

  bool _shouldAnimate() =>
      widget.hasLiveFeed &&
      (widget.speed > 0.1 ||
          widget.leftPwm.abs() > 20 ||
          widget.rightPwm.abs() > 20 ||
          widget.mode == 'ANCHOR' ||
          widget.conveyorState != 0);

  @override
  void initState() {
    super.initState();
    _smoothYaw = widget.yaw;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (_shouldAnimate()) {
      _animController.repeat();
    }
  }

  @override
  void didUpdateWidget(CatamaranMapMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.yaw != widget.yaw) {
      // Shortest-arc angular interpolation to prevent 359° -> 0° spin-around
      final diff = ((widget.yaw - _smoothYaw + 540) % 360) - 180;
      _smoothYaw += diff;
    }
    final animate = _shouldAnimate();
    if (animate && !_animController.isAnimating) {
      _animController.repeat();
    } else if (!animate && _animController.isAnimating) {
      _animController.stop();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Color _resolveStatusCoreColor() {
    if (!widget.hasLiveFeed) return const Color(0xFF64748B); // Slate
    switch (widget.mode) {
      case 'RTH':
        return const Color(0xFF38BDF8); // Sky Cyan
      case 'ANCHOR':
      case 'LOITER':
        return const Color(0xFFFF9F0A); // System Amber
      case 'STOP':
        return const Color(0xFFFF453A); // System Red
      case 'MANUAL':
      case 'SURVEY':
      default:
        return const Color(0xFF30D158); // Apple Vibrant Green
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _resolveStatusCoreColor();
    final isMoving = widget.hasLiveFeed && (widget.speed > 0.1 || widget.leftPwm.abs() > 20 || widget.rightPwm.abs() > 20);
    final isAnchored = widget.hasLiveFeed && widget.mode == 'ANCHOR';

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _smoothYaw),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, currentAngle, child) {
        final stickSolution = widget.headingSolution;
        final double boxSide = widget.size + 84;
        final double stickScreenDeg = stickSolution?.screenAngleDeg ?? currentAngle;
        final Color stickColor = stickSolution?.stickColor ??
            (widget.hasLiveFeed ? const Color(0xFF30D158) : const Color(0xFF94A3B8));
        final double tipDist = widget.size * 0.68;
        final double rad = (stickScreenDeg - 90.0) * pi / 180.0;
        final Offset tipOffset = Offset(cos(rad) * tipDist, sin(rad) * tipDist);

        return Opacity(
          opacity: widget.hasLiveFeed ? 1.0 : 0.60,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: boxSide,
                height: boxSide,
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, _) {
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // Concentric water ripples only when live and moving/anchored
                        if (widget.hasLiveFeed && (isMoving || isAnchored))
                          CustomPaint(
                            size: Size(widget.size + 40, widget.size + 40),
                            painter: _WaterRipplePainter(
                              progress: _animController.value,
                              color: const Color(0xFF38BDF8),
                            ),
                          ),

                        // Heading Stick Arrow (Parts D3, D5, D7)
                        CustomPaint(
                          size: Size(boxSide, boxSide),
                          painter: _HeadingStickPainter(
                            angleDeg: stickScreenDeg,
                            stickLength: tipDist,
                            color: stickColor,
                          ),
                        ),

                        // Rotated Catamaran Body + Sight Cone + Headlights
                        Transform.rotate(
                          angle: stickScreenDeg * pi / 180.0,
                          child: CustomPaint(
                            size: Size(widget.size, widget.size),
                            painter: _CatamaranPainter(
                              statusColor: widget.hasLiveFeed ? statusColor : const Color(0xFF94A3B8),
                              headlightsOn: widget.hasLiveFeed && widget.headlights,
                              conveyorState: widget.hasLiveFeed ? widget.conveyorState : 0,
                              animProgress: _animController.value,
                              leftPwm: widget.hasLiveFeed ? widget.leftPwm : 0,
                              rightPwm: widget.hasLiveFeed ? widget.rightPwm : 0,
                              showRadarCone: widget.hasLiveFeed && widget.showRadarCone,
                            ),
                          ),
                        ),

                        // Tip Label ("247° WSW" or stale "12 s ago") (Parts D3, D7)
                        if (stickSolution != null)
                          Transform.translate(
                            offset: Offset(
                              tipOffset.dx * 1.12,
                              tipOffset.dy * 1.12,
                            ),
                            child: Builder(
                              builder: (ctx) {
                                final p = RivSweepTheme.of(ctx);
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: RivSweepTheme.space8,
                                    vertical: RivSweepTheme.space4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.panelSurface,
                                    borderRadius: RivSweepTheme.borderControl,
                                    border: Border.all(color: stickColor, width: 1.0),
                                  ),
                                  child: Text(
                                    !stickSolution.isAvailable
                                        ? 'No sensor'
                                        : (stickSolution.stickStatus == HeadingStickStatus.staleGrey
                                            ? '${stickSolution.cardinalText} • ${stickSolution.ageText}'
                                            : stickSolution.cardinalText),
                                    style: p.headerLabel.copyWith(
                                      color: stickSolution.stickStatus == HeadingStickStatus.staleGrey
                                          ? p.neutralGreyText
                                          : stickColor,
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),

              // Greyed Last-Known Age Pill when disconnected / stale (B3, H9)
              if (!widget.hasLiveFeed) ...[
                const SizedBox(height: RivSweepTheme.space4),
                Builder(
                  builder: (ctx) {
                    final p = RivSweepTheme.of(ctx);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: RivSweepTheme.space8,
                        vertical: RivSweepTheme.space4,
                      ),
                      decoration: BoxDecoration(
                        color: p.panelSurface,
                        borderRadius: RivSweepTheme.borderControl,
                        border: Border.all(color: p.neutralGrey, width: 1.0),
                      ),
                      child: Text(
                        'last seen ${widget.lastSeenAgeText}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: p.headerLabel.copyWith(color: p.neutralGreyText),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ====================================================================
// 2. HOME DOCKING TARGET PAD MARKER (PLACED UNDERNEATH BOAT)
// ====================================================================

class HomeDockPadMarker extends StatelessWidget {
  final double size;
  final bool isArmed;

  const HomeDockPadMarker({
    super.key,
    this.size = 34.0,
    this.isArmed = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer Glass Docking Ring
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x380F172A), // 22% Translucent dark glass
              border: Border.all(
                color: const Color(0xFF38BDF8).withOpacity(0.85),
                width: 1.6,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4038BDF8),
                  blurRadius: 8.0,
                  spreadRadius: 1.0,
                ),
              ],
            ),
          ),

          // Inner Concentric Target Ring
          Container(
            width: size - 12,
            height: size - 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF38BDF8).withOpacity(0.4),
                width: 1.0,
              ),
            ),
          ),

          // Crisp Pier "H" Icon
          const Center(
            child: Text(
              'H',
              style: TextStyle(
                color: Color(0xFF38BDF8),
                fontFamily: RivSweepTheme.uiFont,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
// 3. CATAMARAN CUSTOM PAINTER (HYDRODYNAMIC TWIN PONTOONS)
// ====================================================================

class _CatamaranPainter extends CustomPainter {
  final Color statusColor;
  final bool headlightsOn;
  final int conveyorState;
  final double animProgress;
  final int leftPwm;
  final int rightPwm;
  final bool showRadarCone;

  _CatamaranPainter({
    required this.statusColor,
    required this.headlightsOn,
    required this.conveyorState,
    required this.animProgress,
    required this.leftPwm,
    required this.rightPwm,
    required this.showRadarCone,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;

    // -------------------------------------------------------------
    // 1. Forward Heading Sight / Radar Cone (38° spread, 48px reach)
    // -------------------------------------------------------------
    if (showRadarCone) {
      final conePaint = Paint()
        ..shader = RadialGradient(
          center: Alignment.bottomCenter,
          radius: 1.0,
          colors: [
            const Color(0xFF38BDF8).withOpacity(0.18),
            const Color(0xFF38BDF8).withOpacity(0.0),
          ],
        ).createShader(Rect.fromLTWH(cx - 24, cy - 54, 48, 54));

      final conePath = Path()
        ..moveTo(cx, cy - 8)
        ..lineTo(cx - 24, cy - 54)
        ..lineTo(cx + 24, cy - 54)
        ..close();
      canvas.drawPath(conePath, conePaint);
    }

    // -------------------------------------------------------------
    // 2. Dual Volumetric Headlight Beams (Forward from Pontoon Bows)
    // -------------------------------------------------------------
    if (headlightsOn) {
      final leftLightPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white.withOpacity(0.45),
            const Color(0xFFFFF7C2).withOpacity(0.0),
          ],
        ).createShader(Rect.fromLTWH(cx - 22, cy - 48, 14, 42));

      final leftBeam = Path()
        ..moveTo(cx - 15, cy - 14)
        ..lineTo(cx - 22, cy - 48)
        ..lineTo(cx - 8, cy - 48)
        ..close();
      canvas.drawPath(leftBeam, leftLightPaint);

      final rightLightPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white.withOpacity(0.45),
            const Color(0xFFFFF7C2).withOpacity(0.0),
          ],
        ).createShader(Rect.fromLTWH(cx + 8, cy - 48, 14, 42));

      final rightBeam = Path()
        ..moveTo(cx + 15, cy - 14)
        ..lineTo(cx + 8, cy - 48)
        ..lineTo(cx + 22, cy - 48)
        ..close();
      canvas.drawPath(rightBeam, rightLightPaint);
    }

    // -------------------------------------------------------------
    // 3. Twin Sleek Pontoons (Port & Starboard)
    // -------------------------------------------------------------
    final pontoonPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF8FAFC), Color(0xFFCBD5E1)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final pontoonBorder = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final shadowPaint = Paint()..color = const Color(0x38000000);

    // Left Pontoon Path
    final leftPontoon = Path()
      ..moveTo(cx - 15, cy - 20) // Hydrodynamic bow tip
      ..quadraticBezierTo(cx - 20, cy - 10, cx - 19, cy + 14)
      ..quadraticBezierTo(cx - 18, cy + 20, cx - 14, cy + 20) // Rounded stern
      ..quadraticBezierTo(cx - 10, cy + 14, cx - 11, cy - 10)
      ..close();

    // Right Pontoon Path
    final rightPontoon = Path()
      ..moveTo(cx + 15, cy - 20) // Hydrodynamic bow tip
      ..quadraticBezierTo(cx + 11, cy - 10, cx + 10, cy + 14)
      ..quadraticBezierTo(cx + 14, cy + 20, cx + 18, cy + 20) // Rounded stern
      ..quadraticBezierTo(cx + 20, cy + 14, cx + 19, cy - 10)
      ..close();

    // Draw inner hull drop shadows
    canvas.save();
    canvas.translate(0, 1.5);
    canvas.drawPath(leftPontoon, shadowPaint);
    canvas.drawPath(rightPontoon, shadowPaint);
    canvas.restore();

    // Draw Pontoon Hulls & Borders
    canvas.drawPath(leftPontoon, pontoonPaint);
    canvas.drawPath(leftPontoon, pontoonBorder);
    canvas.drawPath(rightPontoon, pontoonPaint);
    canvas.drawPath(rightPontoon, pontoonBorder);

    // -------------------------------------------------------------
    // 4. Front Conveyor Scoop (0.85m Span between Bows)
    // -------------------------------------------------------------
    final conveyorRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 11, cy - 18, 22, 10),
      const Radius.circular(2.5),
    );

    final conveyorBg = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(conveyorRect, conveyorBg);

    final conveyorBorder = Paint()
      ..color = const Color(0xFF64748B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawRRect(conveyorRect, conveyorBorder);

    // Animated chevron slats scrolling with conveyor state
    final slatPaint = Paint()
      ..color = conveyorState == 1
          ? const Color(0xFF30D158) // Forward Green
          : (conveyorState == -1 ? const Color(0xFFFF9F0A) : const Color(0xFF94A3B8))
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final scrollOffset = conveyorState != 0 ? (animProgress * 6.0 * (conveyorState == 1 ? -1 : 1)) : 0.0;
    for (int i = 0; i < 3; i++) {
      final y = cy - 16 + ((i * 3.5 + scrollOffset) % 8.0);
      canvas.drawLine(Offset(cx - 8, y), Offset(cx + 8, y), slatPaint);
    }

    // -------------------------------------------------------------
    // 5. Central Electronics Deck & Glowing Status Core
    // -------------------------------------------------------------
    final deckRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 10, cy - 7, 20, 20),
      const Radius.circular(4),
    );

    final deckPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(deckRect, deckPaint);

    final deckRim = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x8CFFFFFF), Color(0x28FFFFFF)],
      ).createShader(deckRect.outerRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(deckRect, deckRim);

    // Status Core Glow & LED
    final coreGlow = Paint()
      ..color = statusColor.withOpacity(0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawCircle(Offset(cx, cy + 3), 4.5, coreGlow);

    final coreLed = Paint()..color = statusColor;
    canvas.drawCircle(Offset(cx, cy + 3), 2.8, coreLed);

    // -------------------------------------------------------------
    // 6. Rear Paddle Wheel Housings & Subtle Water Wakes
    // -------------------------------------------------------------
    final paddlePaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.fill;

    // Stern left & right paddle covers
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 18, cy + 15, 6, 6), const Radius.circular(1.5)),
      paddlePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx + 12, cy + 15, 6, 6), const Radius.circular(1.5)),
      paddlePaint,
    );
  }

  @override
  bool shouldRepaint(_CatamaranPainter oldDelegate) =>
      oldDelegate.statusColor != statusColor ||
      oldDelegate.headlightsOn != headlightsOn ||
      oldDelegate.conveyorState != conveyorState ||
      oldDelegate.animProgress != animProgress ||
      oldDelegate.leftPwm != leftPwm ||
      oldDelegate.rightPwm != rightPwm ||
      oldDelegate.showRadarCone != showRadarCone;
}

// ====================================================================
// 4. WATER RIPPLE PAINTER (EXPANDING CONCENTRIC RADIAL RINGS)
// ====================================================================

class _WaterRipplePainter extends CustomPainter {
  final double progress;
  final Color color;

  _WaterRipplePainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;

    final radius = 18.0 + progress * 24.0;
    final alpha = (1.0 - progress).clamp(0.0, 1.0);

    final ripplePaint = Paint()
      ..color = color.withOpacity(0.25 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(Offset(cx, cy), radius, ripplePaint);
  }

  @override
  bool shouldRepaint(_WaterRipplePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _HeadingStickPainter extends CustomPainter {
  final double angleDeg;
  final double stickLength;
  final Color color;

  _HeadingStickPainter({
    required this.angleDeg,
    required this.stickLength,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final rad = (angleDeg - 90.0) * pi / 180.0;
    final tip = center + Offset(cos(rad) * stickLength, sin(rad) * stickLength);

    final shaftPaint = Paint()
      ..color = color
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(center, tip, shaftPaint);

    // Crisp triangular arrowhead pointing along direction of travel
    const headLen = 9.0;
    const spreadRad = 0.48;
    final leftWing = tip - Offset(cos(rad - spreadRad) * headLen, sin(rad - spreadRad) * headLen);
    final rightWing = tip - Offset(cos(rad + spreadRad) * headLen, sin(rad + spreadRad) * headLen);

    final headPath = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(leftWing.dx, leftWing.dy)
      ..lineTo(rightWing.dx, rightWing.dy)
      ..close();

    canvas.drawPath(headPath, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HeadingStickPainter oldDelegate) =>
      oldDelegate.angleDeg != angleDeg ||
      oldDelegate.stickLength != stickLength ||
      oldDelegate.color != color;
}

