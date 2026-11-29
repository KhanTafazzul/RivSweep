import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class DeviceLocationService {
  static final DeviceLocationService instance = DeviceLocationService._();
  DeviceLocationService._();

  Position? _lastPosition;
  StreamSubscription<Position>? _positionSub;
  final StreamController<Position> _controller = StreamController<Position>.broadcast();

  Position? get lastPosition => _lastPosition;
  LatLng? get currentCoord => _lastPosition != null
      ? LatLng(_lastPosition!.latitude, _lastPosition!.longitude)
      : null;
  double get accuracyMeters => _lastPosition?.accuracy ?? 8.0;
  Stream<Position> get positionStream => _controller.stream;

  Future<bool> init() async {
    // Desktop OS (Windows, macOS, Linux) does not support native mobile GPS streams
    // and geolocator on Windows fires on background threads which crashes the engine.
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return false;
    }

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return false;
      }

      // Fast initial position fetch (timeout 3s so startup is instantaneous)
      try {
        _lastPosition = await Geolocator.getCurrentPosition(
          timeLimit: const Duration(seconds: 3),
        );
        if (_lastPosition != null) {
          _controller.add(_lastPosition!);
        }
      } catch (e) {
        debugPrint('[LOCATION] Initial position quick fetch timeout/fallback: $e');
      }

      // Continuous stream of operator device location
      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2, // 2-meter resolution
      );

      _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(locationSettings: locationSettings).listen(
        (pos) {
          _lastPosition = pos;
          _controller.add(pos);
        },
        onError: (err) {
          debugPrint('[LOCATION] Device stream error: $err');
        },
      );

      return true;
    } catch (e) {
      debugPrint('[LOCATION] DeviceLocationService init exception: $e');
      return false;
    }
  }

  void dispose() {
    _positionSub?.cancel();
    _controller.close();
  }
}
