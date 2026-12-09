import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:river_boat_controller/services/river_router_service.dart';

void main() {
  group('RiverRouterService - splitRouteAtBoat', () {
    test('Splits empty or single-point route gracefully', () {
      final resEmpty = RiverRouterService.splitRouteAtBoat([], const LatLng(26.8618, 80.9475));
      expect(resEmpty.completedCleanedPoints.isEmpty, isTrue);
      expect(resEmpty.remainingPoints.isEmpty, isTrue);

      final singlePoint = [const LatLng(26.8618, 80.9475)];
      final resSingle = RiverRouterService.splitRouteAtBoat(singlePoint, const LatLng(26.8618, 80.9475));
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

      expect(split.completedCleanedPoints.length, greaterThanOrEqualTo(2));
      expect(split.completedCleanedPoints.first.latitude, closeTo(26.850, 0.0001));
      expect(split.remainingPoints.length, greaterThanOrEqualTo(2));
      expect(split.remainingPoints.last.latitude, closeTo(26.854, 0.0001));
    });
  });

  group('RiverRouterService - computeWaterRoute', () {
    test('Direct route along river stretch keeps ONLY 2 waypoints (No 664-bloat)', () {
      const start = LatLng(26.8618, 80.9470);
      const end = LatLng(26.8618, 80.9500); // Straight line along Gomti channel

      final route = RiverRouterService.computeWaterRoute(
        startBoat: start,
        targetHome: end,
      );

      // Must be sparse: exactly 2 waypoints, never hundreds of bloated points!
      expect(route.length, equals(2));
      expect(route.first.latitude, closeTo(start.latitude, 0.0001));
      expect(route.last.latitude, closeTo(end.latitude, 0.0001));
    });

    test('L-shaped river bend routes around corner and caps waypoints <= 28', () {
      const refLat = 26.8592;
      const refLng = 80.9535;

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

      expect(route.length, greaterThanOrEqualTo(2));
      expect(route.length, lessThanOrEqualTo(28));
      expect(route.first.latitude, closeTo(start.latitude, 0.0001));
      expect(route.last.latitude, closeTo(home.latitude, 0.0001));

      for (final pt in route) {
        expect(RiverRouterService.isPointInPolygon(pt, polygon), isTrue);
      }
    });

    test('clampForEsp32 enforces strict <= 28 waypoints for microcontroller RAM', () {
      final manyPoints = List.generate(
        100,
        (i) => LatLng(26.850 + i * 0.0001, 80.950 + i * 0.0001),
      );

      final clamped = RiverRouterService.clampForEsp32(manyPoints, maxPoints: 28);
      expect(clamped.length, lessThanOrEqualTo(28));
      expect(clamped.first, equals(manyPoints.first));
      expect(clamped.last, equals(manyPoints.last));
    });

    test('Screenshot 1, 2, 3 real coordinates strictly stay inside river corridor', () {
      const boat1 = LatLng(26.860656, 80.946263);
      const home1 = LatLng(26.862714, 80.956881);

      final route1 = RiverRouterService.computeWaterRoute(
        startBoat: boat1,
        targetHome: home1,
      );

      print('Route 1 point count: ${route1.length}');
      for (final p in route1) {
        print('  P: ${p.latitude}, ${p.longitude}');
        expect(RiverRouterService.isPointInPolygon(p, RiverRouterService.kDefaultGomtiRiverPolygon), isTrue);
      }

      const boat2 = LatLng(26.862053, 80.957250);
      const home2 = LatLng(26.861326, 80.949461);
      final route2 = RiverRouterService.computeWaterRoute(
        startBoat: boat2,
        targetHome: home2,
      );
      print('Route 2 point count: ${route2.length}');
      for (final p in route2) {
        expect(RiverRouterService.isPointInPolygon(p, RiverRouterService.kDefaultGomtiRiverPolygon), isTrue);
      }

      // Screenshot 3 exact coordinates: River bend between 1090 Crossing and Nishatganj Bridge
      const boat3 = LatLng(26.856219, 80.969313);
      const home3 = LatLng(26.862096, 80.960075);
      final route3 = RiverRouterService.computeWaterRoute(
        startBoat: boat3,
        targetHome: home3,
      );
      print('Route 3 (Screenshot 3 river bend) point count: ${route3.length}');
      for (final p in route3) {
        print('  P3: ${p.latitude}, ${p.longitude}');
        expect(RiverRouterService.isPointInPolygon(p, RiverRouterService.kDefaultGomtiRiverPolygon), isTrue);
      }
      // Must NOT be a direct straight line across land (length must be > 2)
      expect(route3.length, greaterThan(2));
      expect(route3.length, lessThanOrEqualTo(28));
    });

    test('Upper Gomti U-bend (tablet screenshot coordinates) routes along water bend', () {
      const boatU = LatLng(26.888943, 80.911547);
      const homeU = LatLng(26.885696, 80.903201);

      final routeU = RiverRouterService.computeWaterRoute(
        startBoat: boatU,
        targetHome: homeU,
      );

      expect(routeU.length, greaterThan(2));
      expect(routeU.length, lessThanOrEqualTo(28));
      for (final p in routeU) {
        expect(RiverRouterService.isPointInPolygon(p, RiverRouterService.kDefaultGomtiRiverPolygon), isTrue);
      }
      // Route must go around north apex (>= 26.8905), never straight across land peninsula
      expect(routeU.any((p) => p.latitude >= 26.8905), isTrue);
    });
  });
}
