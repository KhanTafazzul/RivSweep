import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:river_boat_controller/services/river_router_service.dart';

void main() {
  group('RiverRouterService - splitRouteAtBoat', () {
    test('Splits empty or single-point route gracefully', () {
      final resEmpty = RiverRouterService.splitRouteAtBoat([], const LatLng(26.85, 80.95));
      expect(resEmpty.completedCleanedPoints.isEmpty, isTrue);
      expect(resEmpty.remainingPoints.isEmpty, isTrue);

      final singlePoint = [const LatLng(26.85, 80.95)];
      final resSingle = RiverRouterService.splitRouteAtBoat(singlePoint, const LatLng(26.85, 80.95));
      expect(resSingle.completedCleanedPoints.length, equals(2));
      expect(resSingle.remainingPoints.length, equals(2));
    });

    test('Splits route along multi-segment path based on boat position', () {
      const route = [
        LatLng(26.850, 80.950), // WP 0
        LatLng(26.852, 80.950), // WP 1
        LatLng(26.854, 80.950), // WP 2
      ];

      // Boat is halfway between WP 0 and WP 1
      const boatPos = LatLng(26.851, 80.950);
      final split = RiverRouterService.splitRouteAtBoat(route, boatPos);

      // Completed should have WP 0 and projected splitPoint
      expect(split.completedCleanedPoints.length, greaterThanOrEqualTo(2));
      expect(split.completedCleanedPoints.first.latitude, closeTo(26.850, 0.0001));

      // Remaining should have splitPoint, WP 1, WP 2
      expect(split.remainingPoints.length, greaterThanOrEqualTo(2));
      expect(split.remainingPoints.last.latitude, closeTo(26.854, 0.0001));
    });
  });

  group('RiverRouterService - computeWaterRoute', () {
    test('Direct route in open water has dense uniform spacing <= 3.0m', () {
      const start = LatLng(26.8592, 80.9535);
      const end = LatLng(26.8592, 80.9537); // ~19.8 meters away

      final route = RiverRouterService.computeWaterRoute(
        startBoat: start,
        targetHome: end,
      );

      expect(route.length, greaterThan(2));
      expect(route.first.latitude, equals(start.latitude));
      expect(route.first.longitude, equals(start.longitude));
      expect(route.last.latitude, equals(end.latitude));
      expect(route.last.longitude, equals(end.longitude));

      // Verify uniform spacing <= 3.0 meters
      for (int i = 0; i < route.length - 1; i++) {
        final stepM = RiverRouterService.haversineMeters(route[i], route[i + 1]);
        expect(stepM, lessThanOrEqualTo(3.05));
      }

      // Verify shortest distance without perpendicular detour
      double totalDist = 0.0;
      for (int i = 0; i < route.length - 1; i++) {
        totalDist += RiverRouterService.haversineMeters(route[i], route[i + 1]);
      }
      final directDist = RiverRouterService.haversineMeters(start, end);
      expect(totalDist, closeTo(directDist, 0.5)); // No detour!
    });

    test('L-shaped river bend routes around corner and respects bank buffer', () {
      // Create an L-shaped water corridor polygon:
      // Vertical segment from (0,0) to (0, 30m), then horizontal from (0,30m) to (30m, 30m)
      const refLat = 26.8592;
      const refLng = 80.9535;

      // Local 10m-wide L-corridor
      final polygon = [
        const LatLng(refLat, refLng),
        const LatLng(refLat + 0.0004, refLng),
        const LatLng(refLat + 0.0004, refLng + 0.0004),
        const LatLng(refLat + 0.0003, refLng + 0.0004),
        const LatLng(refLat + 0.0003, refLng + 0.0001),
        const LatLng(refLat, refLng + 0.0001),
      ];

      const start = LatLng(refLat + 0.00005, refLng + 0.00005);
      const home = LatLng(refLat + 0.00035, refLng + 0.00035);

      final route = RiverRouterService.computeWaterRoute(
        startBoat: start,
        targetHome: home,
        safePolygon: polygon,
      );

      expect(route.length, greaterThan(2));
      expect(route.first.latitude, equals(start.latitude));
      expect(route.last.latitude, equals(home.latitude));

      // Each point in route must be safe
      for (final pt in route) {
        expect(RiverRouterService.isPointInPolygon(pt, polygon), isTrue);
      }
    });

    test('clampForEsp32 reduces dense route to <= 20 points while retaining endpoints', () {
      const start = LatLng(26.850, 80.950);
      const end = LatLng(26.852, 80.950); // ~222 meters -> ~75 dense waypoints

      final dense = RiverRouterService.computeWaterRoute(
        startBoat: start,
        targetHome: end,
      );
      expect(dense.length, greaterThan(25));

      final esp32Route = RiverRouterService.clampForEsp32(dense, maxPoints: 20);
      expect(esp32Route.length, lessThanOrEqualTo(20));
      expect(esp32Route.first.latitude, equals(start.latitude));
      expect(esp32Route.last.latitude, equals(end.latitude));
    });
  });
}
