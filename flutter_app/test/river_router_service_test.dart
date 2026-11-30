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

    test('Computes curved river route between two endpoints', () {
      const start = LatLng(26.850, 80.950);
      const end = LatLng(26.860, 80.960);

      final curvedRoute = RiverRouterService.computeCurvedRiverRoute(
        startBoat: start,
        targetHome: end,
      );

      expect(curvedRoute.length, greaterThanOrEqualTo(2));
      expect(curvedRoute.first.latitude, equals(start.latitude));
      expect(curvedRoute.first.longitude, equals(start.longitude));
      expect(curvedRoute.last.latitude, equals(end.latitude));
      expect(curvedRoute.last.longitude, equals(end.longitude));
    });
  });
}
