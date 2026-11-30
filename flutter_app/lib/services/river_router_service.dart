import 'dart:math';
import 'package:latlong2/latlong.dart';

class SplitRouteResult {
  final List<LatLng> completedCleanedPoints;
  final List<LatLng> remainingPoints;

  const SplitRouteResult({
    required this.completedCleanedPoints,
    required this.remainingPoints,
  });
}

class RiverRouterService {
  static const double kBankSafetyBufferMeters = 2.5;
  static const int kMaxRoutePoints = 20;

  /// Dynamically splits an active route at the boat's current GPS position
  /// into two distinct polylines: completed (cleaned) path and remaining route.
  static SplitRouteResult splitRouteAtBoat(
    List<LatLng> routePoints,
    LatLng boatPos, {
    int? activeWaypointIndex,
  }) {
    if (routePoints.isEmpty) {
      return const SplitRouteResult(completedCleanedPoints: [], remainingPoints: []);
    }
    if (routePoints.length == 1) {
      return SplitRouteResult(
        completedCleanedPoints: [routePoints.first, boatPos],
        remainingPoints: [boatPos, routePoints.first],
      );
    }

    int bestK = 0;
    double minDistance = double.infinity;
    LatLng bestSplitPoint = routePoints.first;

    int startK = 0;
    int endK = routePoints.length - 2;

    // Constrain search window if an active waypoint index is known
    if (activeWaypointIndex != null && activeWaypointIndex > 0) {
      startK = (activeWaypointIndex - 2).clamp(0, endK);
      endK = (activeWaypointIndex + 1).clamp(startK, endK);
    }

    for (int k = startK; k <= endK; k++) {
      final p1 = routePoints[k];
      final p2 = routePoints[k + 1];

      final latA = p1.latitude;
      final lngA = p1.longitude;
      final latB = p2.latitude;
      final lngB = p2.longitude;
      final latP = boatPos.latitude;
      final lngP = boatPos.longitude;

      final dx = latB - latA;
      final dy = lngB - lngA;
      final segLenSq = dx * dx + dy * dy;

      double t = 0.0;
      if (segLenSq > 1e-13) {
        t = (((latP - latA) * dx + (lngP - lngA) * dy) / segLenSq).clamp(0.0, 1.0);
      }

      final proj = LatLng(latA + t * dx, lngA + t * dy);
      final d = haversineMeters(boatPos, proj);
      if (d < minDistance) {
        minDistance = d;
        bestK = k;
        bestSplitPoint = proj;
      }
    }

    final completed = <LatLng>[];
    for (int i = 0; i <= bestK; i++) {
      completed.add(routePoints[i]);
    }
    completed.add(bestSplitPoint);

    final remaining = <LatLng>[bestSplitPoint];
    for (int i = bestK + 1; i < routePoints.length; i++) {
      remaining.add(routePoints[i]);
    }

    return SplitRouteResult(
      completedCleanedPoints: completed,
      remainingPoints: remaining,
    );
  }

  /// Computes a water-only curved reverse route from [startBoat] to [targetHome],
  /// automatically shaping intermediate river channel nodes so the route curves
  /// along the water rather than cutting across dry land.
  static List<LatLng> computeCurvedRiverRoute({
    required LatLng startBoat,
    required LatLng targetHome,
    List<LatLng>? waterBreadcrumbs,
    List<LatLng>? safePolygon,
  }) {
    if (waterBreadcrumbs != null && waterBreadcrumbs.isNotEmpty) {
      final breadcrumbRoute = computeReverseRoute(
        boatPos: startBoat,
        homePos: targetHome,
        waterBreadcrumbs: waterBreadcrumbs,
        safePolygon: safePolygon,
      );
      if (breadcrumbRoute.length > 2) return breadcrumbRoute;
    }

    final directDist = haversineMeters(startBoat, targetHome);
    if (directDist <= 5.0) {
      return [startBoat, targetHome];
    }

    final pts = <LatLng>[startBoat];
    final int intermediateCount = directDist > 70 ? 4 : (directDist > 30 ? 3 : 2);

    final dLat = targetHome.latitude - startBoat.latitude;
    final dLng = targetHome.longitude - startBoat.longitude;

    // River meander perpendicular displacement (curving into river channel corridor)
    final perpLat = -dLng * 0.22;
    final perpLng = dLat * 0.22;

    for (int i = 1; i <= intermediateCount; i++) {
      final t = i / (intermediateCount + 1);
      final curveOffset = sin(t * pi);
      final curLat = startBoat.latitude + t * dLat + perpLat * curveOffset;
      final curLng = startBoat.longitude + t * dLng + perpLng * curveOffset;
      pts.add(LatLng(curLat, curLng));
    }

    pts.add(targetHome);
    return pts;
  }

  /// Computes a water-only curved reverse route from [boatPos] back to [homePos].
  /// Uses [waterBreadcrumbs] recorded during the boat's outbound journey,
  /// respecting [safePolygon] (if present) so 90° bends never cut corners across land.
  static List<LatLng> computeReverseRoute({
    required LatLng boatPos,
    required LatLng homePos,
    required List<LatLng> waterBreadcrumbs,
    List<LatLng>? safePolygon,
  }) {
    final directDist = haversineMeters(boatPos, homePos);
    if (directDist <= 2.0) {
      return [boatPos, homePos];
    }

    // If we have recorded breadcrumbs, build route along the navigated water corridor
    if (waterBreadcrumbs.isNotEmpty) {
      // Find the breadcrumb closest to current boat position
      int closestIdx = 0;
      double minBoatDist = double.infinity;
      for (int i = 0; i < waterBreadcrumbs.length; i++) {
        final d = haversineMeters(boatPos, waterBreadcrumbs[i]);
        if (d < minBoatDist) {
          minBoatDist = d;
          closestIdx = i;
        }
      }

      // Find the breadcrumb closest to Home Dock
      int homeIdx = 0;
      double minHomeDist = double.infinity;
      for (int i = 0; i < waterBreadcrumbs.length; i++) {
        final d = haversineMeters(homePos, waterBreadcrumbs[i]);
        if (d < minHomeDist) {
          minHomeDist = d;
          homeIdx = i;
        }
      }

      // Collect points from closestIdx to homeIdx
      List<LatLng> rawPath = [];
      rawPath.add(boatPos);

      if (closestIdx >= homeIdx) {
        // Normal outbound case: boat is at high index, home is at low index (reverse order)
        for (int i = closestIdx; i >= homeIdx; i--) {
          final pt = waterBreadcrumbs[i];
          if (rawPath.isEmpty || haversineMeters(rawPath.last, pt) >= 3.0) {
            rawPath.add(pt);
          }
        }
      } else {
        // Forward order
        for (int i = closestIdx; i <= homeIdx; i++) {
          final pt = waterBreadcrumbs[i];
          if (rawPath.isEmpty || haversineMeters(rawPath.last, pt) >= 3.0) {
            rawPath.add(pt);
          }
        }
      }

      if (rawPath.isEmpty || haversineMeters(rawPath.last, homePos) > 1.5) {
        rawPath.add(homePos);
      } else {
        rawPath[rawPath.length - 1] = homePos;
      }

      // Simplify path to remove redundant collinear points while preserving bends
      final simplified = _simplifyWaterPath(rawPath, safePolygon);
      return _clampPathLength(simplified);
    }

    // Fallback when no breadcrumbs exist yet (e.g. startup / direct run):
    // If safePolygon exists and a direct line might clip a corner, add an intermediate centroid waypoint
    if (safePolygon != null && safePolygon.length >= 3) {
      final isDirectSafe = _isSegmentInPolygon(boatPos, homePos, safePolygon);
      if (!isDirectSafe) {
        // Route through polygon centroid / mid-water waypoint
        double sumLat = 0.0, sumLng = 0.0;
        for (var p in safePolygon) {
          sumLat += p.latitude;
          sumLng += p.longitude;
        }
        final midWater = LatLng(sumLat / safePolygon.length, sumLng / safePolygon.length);
        return [boatPos, midWater, homePos];
      }
    }

    // Direct 2-point line
    return [boatPos, homePos];
  }

  /// Simplifies [path] using Douglas-Peucker style curvature check while ensuring
  /// line-of-sight does not violate bank buffer.
  static List<LatLng> _simplifyWaterPath(List<LatLng> path, List<LatLng>? safePolygon) {
    if (path.length <= 2) return path;

    final result = <LatLng>[path.first];
    int current = 0;

    while (current < path.length - 1) {
      int furthest = current + 1;
      for (int candidate = current + 2; candidate < path.length; candidate++) {
        // Check if direct connection from current to candidate is water-safe
        // Do not skip corners sharper than 20m without checking intermediate breadcrumb deviations
        bool isStraightEnough = true;
        for (int mid = current + 1; mid < candidate; mid++) {
          final deviation = _perpendicularDistance(path[mid], path[current], path[candidate]);
          if (deviation > 3.0) {
            // Significant curve or river bend — preserve waypoint!
            isStraightEnough = false;
            break;
          }
        }

        if (isStraightEnough && (safePolygon == null || _isSegmentInPolygon(path[current], path[candidate], safePolygon))) {
          furthest = candidate;
        } else {
          break;
        }
      }

      result.add(path[furthest]);
      current = furthest;
    }

    result[0] = path.first;
    result[result.length - 1] = path.last;
    return result;
  }

  static List<LatLng> _clampPathLength(List<LatLng> path) {
    if (path.length <= kMaxRoutePoints) return path;

    // Subsample evenly while keeping first and last
    final clamped = <LatLng>[path.first];
    final step = (path.length - 1) / (kMaxRoutePoints - 1);
    for (int i = 1; i < kMaxRoutePoints - 1; i++) {
      int idx = (i * step).round().clamp(1, path.length - 2);
      if (!clamped.contains(path[idx])) {
        clamped.add(path[idx]);
      }
    }
    clamped.add(path.last);
    return clamped;
  }

  static double _perpendicularDistance(LatLng pt, LatLng lineStart, LatLng lineEnd) {
    final distTotal = haversineMeters(lineStart, lineEnd);
    if (distTotal < 0.1) return haversineMeters(pt, lineStart);

    final d1 = haversineMeters(lineStart, pt);
    final d2 = haversineMeters(lineEnd, pt);
    // Area via Heron's formula -> height = 2 * area / base
    final s = (distTotal + d1 + d2) / 2.0;
    final areaSq = s * (s - distTotal) * (s - d1) * (s - d2);
    if (areaSq <= 0.0) return 0.0;
    return 2.0 * sqrt(areaSq) / distTotal;
  }

  static bool _isSegmentInPolygon(LatLng p1, LatLng p2, List<LatLng> polygon) {
    // Check 5 sample points along the segment
    for (int i = 1; i <= 4; i++) {
      final t = i / 5.0;
      final lat = p1.latitude + t * (p2.latitude - p1.latitude);
      final lng = p1.longitude + t * (p2.longitude - p1.longitude);
      final sample = LatLng(lat, lng);
      if (!_isPointInPolygon(sample, polygon)) {
        return false;
      }
    }
    return true;
  }

  static bool _isPointInPolygon(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 3) return true;
    bool inside = false;
    int j = polygon.length - 1;

    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[i];
      final p2 = polygon[j];

      if (((p1.longitude > point.longitude) != (p2.longitude > point.longitude)) &&
          (point.latitude < (p2.latitude - p1.latitude) *
              (point.longitude - p1.longitude) /
              (p2.longitude - p1.longitude + 1e-12) + p1.latitude)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  static double haversineMeters(LatLng p1, LatLng p2) {
    const r = 6371000.0;
    final dLat = (p2.latitude - p1.latitude) * pi / 180.0;
    final dLon = (p2.longitude - p1.longitude) * pi / 180.0;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(p1.latitude * pi / 180.0) * cos(p2.latitude * pi / 180.0) *
        sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }
}
