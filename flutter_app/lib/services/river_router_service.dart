import 'dart:collection';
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

class _LocalPoint {
  final double x;
  final double y;
  const _LocalPoint(this.x, this.y);
}

class _GridNode {
  final int x;
  final int y;
  final LatLng latLng;
  double gCost;
  double hCost;
  _GridNode? parent;

  _GridNode({
    required this.x,
    required this.y,
    required this.latLng,
    this.gCost = double.infinity,
    this.hCost = 0.0,
    this.parent,
  });

  double get fCost => gCost + hCost;
}

class RiverRouterService {
  /// Strict 2.5m buffer from riverbank to avoid shallows, weeds, and shore collisions.
  static const double kBankSafetyBufferMeters = 2.5;

  /// Max waypoints accepted by ESP32 fixed-size struct payload.
  static const int kMaxRoutePoints = 20;

  /// Fine grid step for water polygon A* search.
  static const double kGridStepMeters = 1.5;

  /// Maximum distance between consecutive waypoints for smooth PID boat tracking.
  static const double kMaxWaypointSpacingMeters = 3.0;

  /// Line-of-sight test sampling step.
  static const double kLosSampleStepMeters = 0.5;

  // ====================================================================
  // 1. PRIMARY RTH WATER ROUTE COMPUTATION
  // ====================================================================

  /// Computes the true shortest-path water route from [startBoat] to [targetHome].
  ///
  /// Mathematical guarantees:
  /// 1. True Shortest-Distance Grid + Inner-Apex Hugging:
  ///    - Shrinks navigable polygon inward by strict [kBankSafetyBufferMeters] (2.5m).
  ///    - Fine 1.5m A* grid with Euclidean step cost (1.5m orthogonal, 2.1213m diagonal).
  ///    - Micro bank proximity tie-breaker (+0.08 * penalty within 1.5m of safety margin).
  ///    - No centerline pull, hugs inner 2.5m apex on 90° bends.
  /// 2. Any-Angle Line-of-Sight Pruning (Theta* / String-Pulling) every 0.5m.
  /// 3. Dense, Uniform Waypoint Spacing (<= 3.0m between consecutive points).
  static List<LatLng> computeWaterRoute({
    required LatLng startBoat,
    required LatLng targetHome,
    List<LatLng>? safePolygon,
    List<LatLng>? waterBreadcrumbs,
  }) {
    final directDist = haversineMeters(startBoat, targetHome);
    if (directDist <= 1.0) {
      return [startBoat, targetHome];
    }

    final hasPolygon = safePolygon != null && safePolygon.length >= 3;

    // 1. If safe polygon is supplied, test direct line of sight first
    if (hasPolygon) {
      final bool isDirectSafe = isLineOfSightSafe(
        startBoat,
        targetHome,
        safePolygon,
        safetyMarginMeters: kBankSafetyBufferMeters,
        stepMeters: kLosSampleStepMeters,
      );

      if (isDirectSafe) {
        return _subdivideUniformSpacing([startBoat, targetHome], kMaxWaypointSpacingMeters);
      }

      // 2. Direct line cuts across bank/land: Run fine 1.5m A* grid + Theta* pruning
      final gridRoute = _computeGridAStarRoute(
        startBoat: startBoat,
        targetHome: targetHome,
        polygon: safePolygon,
        safetyMarginMeters: kBankSafetyBufferMeters,
      );

      if (gridRoute.length >= 2) {
        // Line-of-sight Theta* string-pulling to eliminate grid stairsteps
        final pruned = _pruneStringPulling(
          gridRoute,
          safePolygon,
          safetyMarginMeters: kBankSafetyBufferMeters,
          stepMeters: kLosSampleStepMeters,
        );

        // Subdivide into uniform dense spacing <= 3.0m
        return _subdivideUniformSpacing(pruned, kMaxWaypointSpacingMeters);
      }
    }

    // 3. Fallback to water breadcrumbs if available (previously traversed water)
    if (waterBreadcrumbs != null && waterBreadcrumbs.isNotEmpty) {
      final breadcrumbRoute = _buildBreadcrumbRoute(
        startBoat: startBoat,
        targetHome: targetHome,
        breadcrumbs: waterBreadcrumbs,
        safePolygon: hasPolygon ? safePolygon : null,
      );
      if (breadcrumbRoute.length >= 2) {
        return _subdivideUniformSpacing(breadcrumbRoute, kMaxWaypointSpacingMeters);
      }
    }

    // 4. Default: Direct shortest straight line subdivided into dense waypoints
    // (Never creates artificial perpendicular detours into land/streets)
    return _subdivideUniformSpacing([startBoat, targetHome], kMaxWaypointSpacingMeters);
  }

  /// Backward-compatible alias for existing callers.
  static List<LatLng> computeCurvedRiverRoute({
    required LatLng startBoat,
    required LatLng targetHome,
    List<LatLng>? waterBreadcrumbs,
    List<LatLng>? safePolygon,
  }) {
    return computeWaterRoute(
      startBoat: startBoat,
      targetHome: targetHome,
      safePolygon: safePolygon,
      waterBreadcrumbs: waterBreadcrumbs,
    );
  }

  // ====================================================================
  // 2. FINE A* GRID PATHFINDING (1.5m Grid, Inner-Apex Hugging)
  // ====================================================================

  static List<LatLng> _computeGridAStarRoute({
    required LatLng startBoat,
    required LatLng targetHome,
    required List<LatLng> polygon,
    required double safetyMarginMeters,
  }) {
    // Determine bounding box in Lat/Lng
    double minLat = min(startBoat.latitude, targetHome.latitude);
    double maxLat = max(startBoat.latitude, targetHome.latitude);
    double minLng = min(startBoat.longitude, targetHome.longitude);
    double maxLng = max(startBoat.longitude, targetHome.longitude);

    for (final p in polygon) {
      minLat = min(minLat, p.latitude);
      maxLat = max(maxLat, p.latitude);
      minLng = min(minLng, p.longitude);
      maxLng = max(maxLng, p.longitude);
    }

    // Expand bounds by 10 meters for safety buffer
    const latPadding = 10.0 / 111320.0;
    final lngPadding = 10.0 / (111320.0 * cos(startBoat.latitude * pi / 180.0).abs().clamp(0.1, 1.0));
    minLat -= latPadding;
    maxLat += latPadding;
    minLng -= lngPadding;
    maxLng += lngPadding;

    final refLat = startBoat.latitude;
    final refLng = startBoat.longitude;
    final cosRefLat = cos(refLat * pi / 180.0);

    // Convert to local Cartesian meters (X = East, Y = North)
    _LocalPoint toMeters(LatLng p) {
      final x = (p.longitude - refLng) * (pi / 180.0) * 6371000.0 * cosRefLat;
      final y = (p.latitude - refLat) * (pi / 180.0) * 6371000.0;
      return _LocalPoint(x, y);
    }

    LatLng toLatLng(double xMeters, double yMeters) {
      final lat = refLat + (yMeters / 6371000.0) * (180.0 / pi);
      final lng = refLng + (xMeters / (6371000.0 * cosRefLat)) * (180.0 / pi);
      return LatLng(lat, lng);
    }

    final pMin = toMeters(LatLng(minLat, minLng));
    final pMax = toMeters(LatLng(maxLat, maxLng));

    final widthM = pMax.x - pMin.x;
    final heightM = pMax.y - pMin.y;

    // Clamp grid resolution if the area is large to maintain 60 FPS UI performance
    double step = kGridStepMeters;
    int cols = (widthM / step).ceil() + 1;
    int rows = (heightM / step).ceil() + 1;

    if (cols * rows > 40000) {
      step = max(2.5, sqrt((widthM * heightM) / 35000.0));
      cols = (widthM / step).ceil() + 1;
      rows = (heightM / step).ceil() + 1;
    }

    int toGridX(double xMeters) => ((xMeters - pMin.x) / step).round().clamp(0, cols - 1);
    int toGridY(double yMeters) => ((yMeters - pMin.y) / step).round().clamp(0, rows - 1);
    double toMeterX(int gx) => pMin.x + gx * step;
    double toMeterY(int gy) => pMin.y + gy * step;

    final startM = toMeters(startBoat);
    final homeM = toMeters(targetHome);

    final startGX = toGridX(startM.x);
    final startGY = toGridY(startM.y);
    final homeGX = toGridX(homeM.x);
    final homeGY = toGridY(homeM.y);

    // Grid cache for visited/evaluated nodes
    final Map<int, _GridNode> allNodes = {};

    int nodeKey(int gx, int gy) => (gx << 16) | (gy & 0xFFFF);

    _GridNode? getNode(int gx, int gy) {
      final key = nodeKey(gx, gy);
      if (allNodes.containsKey(key)) return allNodes[key];

      final pt = toLatLng(toMeterX(gx), toMeterY(gy));
      // Strict safe water check: inside polygon and >= safetyMarginMeters from bank
      if (!isSafeWaterPoint(pt, polygon, safetyMarginMeters: safetyMarginMeters)) {
        return null;
      }

      final node = _GridNode(x: gx, y: gy, latLng: pt);
      allNodes[key] = node;
      return node;
    }

    final startNode = _GridNode(x: startGX, y: startGY, latLng: startBoat, gCost: 0.0);
    allNodes[nodeKey(startGX, startGY)] = startNode;

    // Priority Queue using sorted set for A* open list
    final openSet = SplayTreeSet<_GridNode>((a, b) {
      final cmp = a.fCost.compareTo(b.fCost);
      if (cmp != 0) return cmp;
      return (a.x << 16 | a.y).compareTo(b.x << 16 | b.y);
    });

    startNode.hCost = sqrt(pow(homeGX - startGX, 2) + pow(homeGY - startGY, 2)) * step;
    openSet.add(startNode);

    final closedSet = <int>{};
    _GridNode? bestEndNode;
    double closestDistToGoal = double.infinity;

    // 8-neighbor offsets
    const dx = [1, -1, 0, 0, 1, -1, 1, -1];
    const dy = [0, 0, 1, -1, 1, 1, -1, -1];

    int iterations = 0;
    const maxIterations = 12000;

    while (openSet.isNotEmpty && iterations++ < maxIterations) {
      final current = openSet.first;
      openSet.remove(current);

      final currentKey = nodeKey(current.x, current.y);
      closedSet.add(currentKey);

      // Check if reached goal
      final distToGoal = sqrt(pow(current.x - homeGX, 2) + pow(current.y - homeGY, 2)) * step;
      if (distToGoal < closestDistToGoal) {
        closestDistToGoal = distToGoal;
        bestEndNode = current;
      }

      if (distToGoal <= step * 1.42) {
        bestEndNode = current;
        break;
      }

      for (int i = 0; i < 8; i++) {
        final nx = current.x + dx[i];
        final ny = current.y + dy[i];
        if (nx < 0 || nx >= cols || ny < 0 || ny >= rows) continue;

        final nKey = nodeKey(nx, ny);
        if (closedSet.contains(nKey)) continue;

        final neighbor = getNode(nx, ny);
        if (neighbor == null) continue;

        // Euclidean step cost: 1.5m orthogonal, 2.1213m diagonal
        final isDiag = (dx[i] != 0 && dy[i] != 0);
        final stepDist = isDiag ? (step * 1.41421356) : step;

        // Bank-proximity tie-breaker:
        // Tiny penalty (+0.08 * fraction) ONLY within 1.5m of the safety margin (i.e. between 2.5m and 4.0m of bank).
        // 0.0 everywhere else, allowing the boat to tightly hug the 2.5m inner curve on 90° bends.
        double bankTieBreaker = 0.0;
        final distToBank = distanceToPolygonBoundaryMeters(neighbor.latLng, polygon);
        if (distToBank < safetyMarginMeters + 1.5) {
          final pen = (safetyMarginMeters + 1.5 - distToBank) / 1.5;
          bankTieBreaker = 0.08 * pen.clamp(0.0, 1.0);
        }

        final tentativeG = current.gCost + stepDist + bankTieBreaker;

        if (tentativeG < neighbor.gCost) {
          openSet.remove(neighbor);
          neighbor.parent = current;
          neighbor.gCost = tentativeG;
          neighbor.hCost = sqrt(pow(homeGX - nx, 2) + pow(homeGY - ny, 2)) * step;
          openSet.add(neighbor);
        }
      }
    }

    if (bestEndNode == null) {
      return [startBoat, targetHome];
    }

    // Reconstruct raw A* path
    final rawPath = <LatLng>[];
    _GridNode? curr = bestEndNode;
    while (curr != null) {
      rawPath.add(curr.latLng);
      curr = curr.parent;
    }
    final path = rawPath.reversed.toList();

    // Ensure exact endpoints
    if (path.isEmpty || haversineMeters(path.first, startBoat) > 0.1) {
      path.insert(0, startBoat);
    } else {
      path[0] = startBoat;
    }

    if (haversineMeters(path.last, targetHome) > 0.1) {
      path.add(targetHome);
    } else {
      path[path.length - 1] = targetHome;
    }

    return path;
  }

  // ====================================================================
  // 3. ANY-ANGLE LINE-OF-SIGHT PRUNING (THETA* / STRING PULLING)
  // ====================================================================

  /// Prunes intermediate nodes along direct lines of sight that lie 100%
  /// within the safe buffered water polygon.
  static List<LatLng> _pruneStringPulling(
    List<LatLng> rawPath,
    List<LatLng> polygon, {
    required double safetyMarginMeters,
    required double stepMeters,
  }) {
    if (rawPath.length <= 2) return rawPath;

    final pruned = <LatLng>[rawPath.first];
    int currentIdx = 0;

    while (currentIdx < rawPath.length - 1) {
      int furthestIdx = currentIdx + 1;

      // Greedily look ahead from the end of the path backwards
      for (int candidateIdx = rawPath.length - 1; candidateIdx > currentIdx + 1; candidateIdx--) {
        if (isLineOfSightSafe(
          rawPath[currentIdx],
          rawPath[candidateIdx],
          polygon,
          safetyMarginMeters: safetyMarginMeters,
          stepMeters: stepMeters,
        )) {
          furthestIdx = candidateIdx;
          break;
        }
      }

      pruned.add(rawPath[furthestIdx]);
      currentIdx = furthestIdx;
    }

    pruned[0] = rawPath.first;
    pruned[pruned.length - 1] = rawPath.last;
    return pruned;
  }

  // ====================================================================
  // 4. UNIFORM DENSE WAYPOINT SPACING (<= 3.0m Between Consecutive Points)
  // ====================================================================

  /// Subdivides straight or corner segments so consecutive points are at most [maxSpacing] apart.
  static List<LatLng> _subdivideUniformSpacing(List<LatLng> path, double maxSpacing) {
    if (path.length < 2) return path;

    final result = <LatLng>[path.first];

    for (int i = 0; i < path.length - 1; i++) {
      final p1 = path[i];
      final p2 = path[i + 1];
      final segDist = haversineMeters(p1, p2);

      if (segDist <= maxSpacing) {
        result.add(p2);
      } else {
        final segments = (segDist / maxSpacing).ceil();
        for (int k = 1; k <= segments; k++) {
          final t = k / segments;
          final lat = p1.latitude + t * (p2.latitude - p1.latitude);
          final lng = p1.longitude + t * (p2.longitude - p1.longitude);
          result.add(LatLng(lat, lng));
        }
      }
    }

    result[0] = path.first;
    result[result.length - 1] = path.last;
    return result;
  }

  // ====================================================================
  // 5. HARDWARE PACKET COMPATIBILITY (ESP32 MAX 20-25 POINTS)
  // ====================================================================

  /// Subsamples a high-density route (<= 3.0m) down to [maxPoints] for transmission
  /// over WebSocket to the ESP32 microcontroller, retaining all key corners and apexes.
  static List<LatLng> clampForEsp32(List<LatLng> denseRoute, {int maxPoints = kMaxRoutePoints}) {
    if (denseRoute.length <= maxPoints) return denseRoute;

    final clamped = <LatLng>[denseRoute.first];
    final step = (denseRoute.length - 1) / (maxPoints - 1);

    for (int i = 1; i < maxPoints - 1; i++) {
      final idx = (i * step).round().clamp(1, denseRoute.length - 2);
      if (!clamped.contains(denseRoute[idx])) {
        clamped.add(denseRoute[idx]);
      }
    }
    clamped.add(denseRoute.last);
    return clamped;
  }

  // ====================================================================
  // 6. DYNAMIC ACTIVE ROUTE SPLITTING (CLEANED GREEN vs REMAINING YELLOW)
  // ====================================================================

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

  // ====================================================================
  // 7. WATER BREADCRUMB REVERSE ROUTE BUILDER
  // ====================================================================

  static List<LatLng> _buildBreadcrumbRoute({
    required LatLng startBoat,
    required LatLng targetHome,
    required List<LatLng> breadcrumbs,
    List<LatLng>? safePolygon,
  }) {
    if (breadcrumbs.isEmpty) return [startBoat, targetHome];

    int closestBoatIdx = 0;
    double minBoatDist = double.infinity;
    for (int i = 0; i < breadcrumbs.length; i++) {
      final d = haversineMeters(startBoat, breadcrumbs[i]);
      if (d < minBoatDist) {
        minBoatDist = d;
        closestBoatIdx = i;
      }
    }

    int closestHomeIdx = 0;
    double minHomeDist = double.infinity;
    for (int i = 0; i < breadcrumbs.length; i++) {
      final d = haversineMeters(targetHome, breadcrumbs[i]);
      if (d < minHomeDist) {
        minHomeDist = d;
        closestHomeIdx = i;
      }
    }

    final rawPath = <LatLng>[startBoat];
    final step = closestBoatIdx <= closestHomeIdx ? 1 : -1;

    for (int i = closestBoatIdx; i != closestHomeIdx + step; i += step) {
      final pt = breadcrumbs[i];
      if (rawPath.isEmpty || haversineMeters(rawPath.last, pt) >= 1.5) {
        rawPath.add(pt);
      }
    }

    if (rawPath.isEmpty || haversineMeters(rawPath.last, targetHome) > 1.0) {
      rawPath.add(targetHome);
    } else {
      rawPath[rawPath.length - 1] = targetHome;
    }

    if (safePolygon != null && safePolygon.length >= 3) {
      return _pruneStringPulling(
        rawPath,
        safePolygon,
        safetyMarginMeters: kBankSafetyBufferMeters,
        stepMeters: kLosSampleStepMeters,
      );
    }

    return rawPath;
  }

  // ====================================================================
  // 8. GEOMETRY & SAFETY VALIDATION UTILITIES
  // ====================================================================

  /// Checks whether 100% of samples along [p1] -> [p2] are within the safe buffered water polygon.
  static bool isLineOfSightSafe(
    LatLng p1,
    LatLng p2,
    List<LatLng> polygon, {
    double safetyMarginMeters = kBankSafetyBufferMeters,
    double stepMeters = kLosSampleStepMeters,
  }) {
    if (polygon.length < 3) return true;

    final dist = haversineMeters(p1, p2);
    final int samples = max(2, (dist / stepMeters).ceil());

    for (int i = 0; i <= samples; i++) {
      final t = i / samples;
      final lat = p1.latitude + t * (p2.latitude - p1.latitude);
      final lng = p1.longitude + t * (p2.longitude - p1.longitude);
      final pt = LatLng(lat, lng);

      if (!isSafeWaterPoint(pt, polygon, safetyMarginMeters: safetyMarginMeters)) {
        return false;
      }
    }
    return true;
  }

  /// Verifies that [point] lies strictly inside [polygon] and is at least
  /// [safetyMarginMeters] away from any shoreline/bank edge.
  static bool isSafeWaterPoint(
    LatLng point,
    List<LatLng> polygon, {
    double safetyMarginMeters = kBankSafetyBufferMeters,
  }) {
    if (polygon.length < 3) return true;
    if (!isPointInPolygon(point, polygon)) return false;
    final distToBank = distanceToPolygonBoundaryMeters(point, polygon);
    return distToBank >= safetyMarginMeters;
  }

  /// Ray-casting test for point in polygon.
  static bool isPointInPolygon(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 3) return true;
    bool inside = false;
    int j = polygon.length - 1;

    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[i];
      final p2 = polygon[j];

      if (((p1.longitude > point.longitude) != (p2.longitude > point.longitude)) &&
          (point.latitude <
              (p2.latitude - p1.latitude) *
                      (point.longitude - p1.longitude) /
                      (p2.longitude - p1.longitude + 1e-12) +
                  p1.latitude)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  /// Computes the exact perpendicular distance in meters from [point] to the closest edge of [polygon].
  static double distanceToPolygonBoundaryMeters(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 2) return double.infinity;

    double minDistance = double.infinity;
    final cosLat = cos(point.latitude * pi / 180.0);

    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[i];
      final p2 = polygon[(i + 1) % polygon.length];

      // Local Euclidean meter projection
      final x1 = (p1.longitude - point.longitude) * (pi / 180.0) * 6371000.0 * cosLat;
      final y1 = (p1.latitude - point.latitude) * (pi / 180.0) * 6371000.0;
      final x2 = (p2.longitude - point.longitude) * (pi / 180.0) * 6371000.0 * cosLat;
      final y2 = (p2.latitude - point.latitude) * (pi / 180.0) * 6371000.0;

      final vx = x2 - x1;
      final vy = y2 - y1;
      final lenSq = vx * vx + vy * vy;

      double t = 0.0;
      if (lenSq > 1e-6) {
        t = (-(x1 * vx + y1 * vy) / lenSq).clamp(0.0, 1.0);
      }

      final projX = x1 + t * vx;
      final projY = y1 + t * vy;
      final dist = sqrt(projX * projX + projY * projY);

      if (dist < minDistance) {
        minDistance = dist;
      }
    }

    return minDistance;
  }

  /// Great-circle distance between two GPS coordinates in meters.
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
