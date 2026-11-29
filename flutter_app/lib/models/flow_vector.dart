import 'package:latlong2/latlong.dart';

class FlowVector {
  final int? id;
  final LatLng startPoint;
  final LatLng endPoint;
  final double speedMps;
  final double bearingDeg;
  final DateTime timestamp;

  FlowVector({
    this.id,
    required this.startPoint,
    required this.endPoint,
    required this.speedMps,
    required this.bearingDeg,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'start_lat': startPoint.latitude,
      'start_lng': startPoint.longitude,
      'end_lat': endPoint.latitude,
      'end_lng': endPoint.longitude,
      'speed_mps': speedMps,
      'bearing_deg': bearingDeg,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory FlowVector.fromMap(Map<String, dynamic> map) {
    return FlowVector(
      id: map['id'] as int?,
      startPoint: LatLng(
        (map['start_lat'] as num).toDouble(),
        (map['start_lng'] as num).toDouble(),
      ),
      endPoint: LatLng(
        (map['end_lat'] as num).toDouble(),
        (map['end_lng'] as num).toDouble(),
      ),
      speedMps: (map['speed_mps'] as num).toDouble(),
      bearingDeg: (map['bearing_deg'] as num).toDouble(),
      timestamp: DateTime.parse(map['timestamp'] as String),
    );
  }
}
