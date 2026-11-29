import 'package:latlong2/latlong.dart';

class MissionWaypoint {
  final int index;
  final LatLng point;
  bool reached;

  MissionWaypoint({
    required this.index,
    required this.point,
    this.reached = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'index': index,
      'lat': point.latitude,
      'lng': point.longitude,
      'reached': reached,
    };
  }

  factory MissionWaypoint.fromJson(Map<String, dynamic> json) {
    return MissionWaypoint(
      index: json['index'] as int,
      point: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      ),
      reached: json['reached'] as bool? ?? false,
    );
  }
}
