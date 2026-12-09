import 'dart:math';
import 'package:flutter/material.dart';

/// Visual health state of the boat heading stick on the map (Part D7).
enum HeadingStickStatus {
  /// Live telemetry, steady course -> Green
  liveGreen,

  /// Live telemetry, yaw rate > 15 deg/s -> Amber
  turningAmber,

  /// Telemetry stale (>= 2s) or disconnected -> Grey + age label
  staleGrey,
}

class HeadingSolution {
  final double trueHeadingDeg;
  final double screenAngleDeg;
  final double declinationDeg;
  final String activeSource; // 'IMU' or 'GPS+IMU' or 'NO IMU'
  final String cardinalText; // e.g. '247° WSW' or 'No sensor'
  final double turnRateDegPerSec;
  final HeadingStickStatus stickStatus;
  final String ageText; // e.g. '12 s ago' when stale
  final bool isAvailable;

  const HeadingSolution({
    required this.trueHeadingDeg,
    required this.screenAngleDeg,
    required this.declinationDeg,
    required this.activeSource,
    required this.cardinalText,
    required this.turnRateDegPerSec,
    required this.stickStatus,
    required this.ageText,
    this.isAvailable = true,
  });

  Color get stickColor {
    switch (stickStatus) {
      case HeadingStickStatus.liveGreen:
        return const Color(0xFF30D158);
      case HeadingStickStatus.turningAmber:
        return const Color(0xFFFF9F0A);
      case HeadingStickStatus.staleGrey:
        return const Color(0xFF94A3B8);
    }
  }
}

/// Offline geomagnetic declination, low-pass shortest-path heading filter,
/// IMU + GPS Course-Over-Ground fusion, and map-bearing conversion (Part D).
class CompassHeadingMath {
  static const double gpsBlendSpeedThresholdMps = 0.6;
  static const double turnRateAmberThresholdDegPerSec = 15.0;

  static const List<String> _compass16Points = <String>[
    'N',
    'NNE',
    'NE',
    'ENE',
    'E',
    'ESE',
    'SE',
    'SSE',
    'S',
    'SSW',
    'SW',
    'WSW',
    'W',
    'WNW',
    'NW',
    'NNW',
  ];

  /// Wraps any angle into [0, 360).
  static double wrap360(double deg) {
    final res = deg % 360.0;
    return res < 0 ? res + 360.0 : res;
  }

  /// Shortest signed angular delta from [fromDeg] to [toDeg] in [-180, 180).
  static double shortestDeltaDeg(double fromDeg, double toDeg) {
    return ((toDeg - fromDeg + 540.0) % 360.0) - 180.0;
  }

  /// Exponential low-pass filter along the shortest arc across 0°/360° (D6).
  static double lowPassAngleDeg(
    double currentDeg,
    double targetDeg, {
    double alpha = 0.28,
  }) {
    final clampedAlpha = alpha.clamp(0.0, 1.0);
    final delta = shortestDeltaDeg(currentDeg, targetDeg);
    return wrap360(currentDeg + clampedAlpha * delta);
  }

  /// Converts true heading clockwise from North into screen rotation angle
  /// by subtracting [mapBearingDeg] (D5).
  static double trueHeadingToScreenAngleDeg(
    double trueHeadingDeg,
    double mapBearingDeg,
  ) {
    return wrap360(trueHeadingDeg - mapBearingDeg);
  }

  /// Formats degrees and 16-point cardinal direction, e.g. '247° WSW' (D3).
  static String formatHeadingCardinal(double trueHeadingDeg) {
    final normalized = wrap360(trueHeadingDeg);
    final idx = ((normalized / 22.5).round()) % 16;
    final roundedDeg = normalized.round() % 360;
    return '$roundedDeg° ${_compass16Points[idx]}';
  }

  /// Formats human-readable age string, e.g. '12 s ago' or '3 min ago' (B3, D7).
  static String formatAge(Duration age) {
    final secs = age.inSeconds;
    if (secs <= 0) return 'just now';
    if (secs < 60) return '$secs s ago';
    final mins = age.inMinutes;
    if (mins < 60) return '$mins min ago';
    final hours = age.inHours;
    return '$hours h ago';
  }

  /// Offline WMM2025 degree-2 spherical-harmonic geomagnetic declination
  /// model (East positive, West negative) so compass and map agree on true north (D8).
  static double magneticDeclinationDeg(double latDeg, double lngDeg) {
    if (!latDeg.isFinite || !lngDeg.isFinite) return 0.0;
    final latRad = latDeg.clamp(-85.0, 85.0) * pi / 180.0;
    final phi = lngDeg * pi / 180.0; // East longitude in rad
    final cLat = cos(latRad); // sin(theta)
    final sLat = sin(latRad); // cos(theta)
    if (cLat.abs() < 1e-6) return 0.0;

    // WMM2025 Schmidt semi-normalized Gauss coefficients (nT, degree 1 & 2)
    const double g10 = -29350.0;
    const double g11 = -1410.0;
    const double h11 = 4545.0;
    const double g20 = -2556.0;
    const double g21 = 2951.0;
    const double h21 = -3133.0;
    const double g22 = 1648.0;
    const double h22 = -815.0;
    const double sqrt3 = 1.7320508075688772;
    const double sqrt3Half = sqrt3 / 2.0;

    final cPhi = cos(phi);
    final sPhi = sin(phi);
    final c2Phi = cos(2 * phi);
    final s2Phi = sin(2 * phi);

    // Northward intensity X = +dV/d(theta)
    final xNorth =
        -g10 * cLat +
        (g11 * cPhi + h11 * sPhi) * sLat +
        g20 * (-3.0 * sLat * cLat) +
        sqrt3 * (g21 * cPhi + h21 * sPhi) * (cLat * cLat - sLat * sLat) +
        sqrt3Half * (g22 * c2Phi + h22 * s2Phi) * (2.0 * cLat * sLat);

    // Eastward intensity Y = -(1 / sin(theta)) * dV/d(phi)
    final yEast =
        (g11 * sPhi - h11 * cPhi) +
        sqrt3 * sLat * (g21 * sPhi - h21 * cPhi) +
        sqrt3 * cLat * (g22 * s2Phi - h22 * c2Phi);

    final declDeg = atan2(yEast, xNorth) * 180.0 / pi;
    return declDeg.isFinite ? declDeg.clamp(-45.0, 45.0) : 0.0;
  }

  /// Blends magnetic-declination-corrected IMU yaw with GPS course-over-ground
  /// when boat speed exceeds [gpsBlendSpeedThresholdMps] (D4).
  static ({double trueHeadingDeg, String source}) fuseHeading({
    required double imuMagneticYawDeg,
    required double declinationDeg,
    required double speedMps,
    double? gpsCourseDeg,
  }) {
    final imuTrue = wrap360(imuMagneticYawDeg + declinationDeg);
    if (gpsCourseDeg != null &&
        gpsCourseDeg.isFinite &&
        speedMps > gpsBlendSpeedThresholdMps) {
      // Shortest-path circular weighted blend (65% GPS COG, 35% true IMU)
      final delta = shortestDeltaDeg(imuTrue, wrap360(gpsCourseDeg));
      return (
        trueHeadingDeg: wrap360(imuTrue + 0.65 * delta),
        source: 'GPS+IMU',
      );
    }
    return (trueHeadingDeg: imuTrue, source: 'IMU');
  }

  /// Computes full [HeadingSolution] including turn-rate amber & stale grey states.
  static HeadingSolution evaluate({
    required double imuMagneticYawDeg,
    required double lat,
    required double lng,
    required double speedMps,
    required double mapBearingDeg,
    required bool hasLiveTelemetry,
    required Duration telemetryAge,
    double? gpsCourseDeg,
    double? previousSmoothedHeadingDeg,
    double dtSeconds = 1.0,
    double filterAlpha = 0.28,
    bool headingSensorAvailable = true,
  }) {
    if (hasLiveTelemetry && !headingSensorAvailable) {
      return HeadingSolution(
        trueHeadingDeg: 0.0,
        screenAngleDeg: wrap360(-mapBearingDeg),
        declinationDeg: magneticDeclinationDeg(lat, lng),
        activeSource: 'NO IMU',
        cardinalText: 'No sensor',
        turnRateDegPerSec: 0.0,
        stickStatus: HeadingStickStatus.staleGrey,
        ageText: 'no IMU',
        isAvailable: false,
      );
    }
    final decl = magneticDeclinationDeg(lat, lng);
    final fused = fuseHeading(
      imuMagneticYawDeg: imuMagneticYawDeg,
      declinationDeg: decl,
      speedMps: speedMps,
      gpsCourseDeg: gpsCourseDeg,
    );

    final prev = previousSmoothedHeadingDeg ?? fused.trueHeadingDeg;
    final smoothed = lowPassAngleDeg(prev, fused.trueHeadingDeg, alpha: filterAlpha);
    final safeDt = dtSeconds > 0.05 ? dtSeconds : 0.05;
    final turnRate = shortestDeltaDeg(prev, fused.trueHeadingDeg).abs() / safeDt;

    final bool isStale = !hasLiveTelemetry || telemetryAge.inMilliseconds >= 2000;
    final HeadingStickStatus status;
    if (isStale) {
      status = HeadingStickStatus.staleGrey;
    } else if (turnRate > turnRateAmberThresholdDegPerSec) {
      status = HeadingStickStatus.turningAmber;
    } else {
      status = HeadingStickStatus.liveGreen;
    }

    return HeadingSolution(
      trueHeadingDeg: smoothed,
      screenAngleDeg: trueHeadingToScreenAngleDeg(smoothed, mapBearingDeg),
      declinationDeg: decl,
      activeSource: fused.source,
      cardinalText: formatHeadingCardinal(smoothed),
      turnRateDegPerSec: turnRate,
      stickStatus: status,
      ageText: formatAge(telemetryAge),
    );
  }
}
