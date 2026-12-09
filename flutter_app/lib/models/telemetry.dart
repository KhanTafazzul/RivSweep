class TelemetryData {
  final double lat;
  final double lng;
  final bool gpsFix;
  final double yaw;
  final double speed;
  final double turbidity;
  final double batteryPct;
  final double batteryV;
  final double driverTemp;
  final bool thermalThrottle;
  final bool headlights;
  final bool brakelights;
  final int conveyor;
  final String mode;
  final bool drifting;
  final bool jamClearing;
  final double trimL;
  final double trimR;
  final DateTime timestamp;

  // RTH and Safety Limit Telemetry
  final int rthSeq;
  final String rthStage;
  final int rthWpIdx;
  final int rthWpTotal;
  final double distHome;
  final double maxDistM;
  final bool limitEnabled;
  final bool limitTriggered;
  final String fwVer;
  final String chip;
  final String variant;
  final int chipRev;
  final int flashMb;
  final bool imuOk;
  final bool gpsOk;
  final bool battOk;
  final bool tempOk;
  final bool turbOk;
  final String sensorErr;
  final String displayDriver;
  final String displayProfile;

  const TelemetryData({
    required this.lat,
    required this.lng,
    required this.gpsFix,
    required this.yaw,
    required this.speed,
    required this.turbidity,
    required this.batteryPct,
    required this.batteryV,
    required this.driverTemp,
    required this.thermalThrottle,
    required this.headlights,
    this.brakelights = false,
    required this.conveyor,
    required this.mode,
    required this.drifting,
    required this.jamClearing,
    required this.trimL,
    required this.trimR,
    required this.timestamp,
    this.rthSeq = 0,
    this.rthStage = 'IDLE',
    this.rthWpIdx = 0,
    this.rthWpTotal = 0,
    this.distHome = 0.0,
    this.maxDistM = 100.0,
    this.limitEnabled = true,
    this.limitTriggered = false,
    this.fwVer = '1.0.0',
    this.chip = 'esp32',
    this.variant = 'ESP32',
    this.chipRev = 0,
    this.flashMb = 4,
    this.imuOk = true,
    this.gpsOk = true,
    this.battOk = true,
    this.tempOk = true,
    this.turbOk = true,
    this.sensorErr = 'NONE',
    this.displayDriver = 'none',
    this.displayProfile = 'auto',
  });

  bool get hasValidGpsCoord => gpsFix && (lat.abs() > 0.001 || lng.abs() > 0.001);

  factory TelemetryData.initial() {
    return TelemetryData(
      lat: 26.85920,
      lng: 80.95350,
      gpsFix: true,
      yaw: 0.0,
      speed: 0.0,
      turbidity: 15.0,
      batteryPct: 100.0,
      batteryV: 12.6,
      driverTemp: 32.0,
      thermalThrottle: false,
      headlights: false,
      brakelights: false,
      conveyor: 0,
      mode: 'MANUAL',
      drifting: false,
      jamClearing: false,
      trimL: 1.0,
      trimR: 1.0,
      timestamp: DateTime.now(),
      rthSeq: 0,
      rthStage: 'IDLE',
      rthWpIdx: 0,
      rthWpTotal: 0,
      distHome: 0.0,
      maxDistM: 100.0,
      limitEnabled: true,
      limitTriggered: false,
      fwVer: '1.0.0',
    );
  }

  factory TelemetryData.fromJson(Map<String, dynamic> json) {
    return TelemetryData(
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      gpsFix: json['gps_fix'] as bool? ?? false,
      yaw: (json['yaw'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as num?)?.toDouble() ?? 0.0,
      turbidity: (json['turbidity'] as num?)?.toDouble() ?? 0.0,
      batteryPct: (json['battery_pct'] as num?)?.toDouble() ?? 0.0,
      batteryV: (json['battery_v'] as num?)?.toDouble() ?? 0.0,
      driverTemp: (json['driver_temp'] as num?)?.toDouble() ?? 0.0,
      thermalThrottle: json['thermal_throttle'] as bool? ?? false,
      headlights: json['headlights'] as bool? ?? false,
      brakelights: json['brakelights'] as bool? ?? false,
      conveyor: (json['conveyor'] as num?)?.toInt() ?? 0,
      mode: json['mode'] as String? ?? 'MANUAL',
      drifting: json['drifting'] as bool? ?? false,
      jamClearing: json['jam_clearing'] as bool? ?? false,
      trimL: (json['trim_l'] as num?)?.toDouble() ?? 1.0,
      trimR: (json['trim_r'] as num?)?.toDouble() ?? 1.0,
      timestamp: DateTime.now(),
      rthSeq: (json['rth_seq'] as num?)?.toInt() ?? 0,
      rthStage: json['rth_stage'] as String? ?? 'IDLE',
      rthWpIdx: (json['rth_wp_idx'] as num?)?.toInt() ?? 0,
      rthWpTotal: (json['rth_wp_total'] as num?)?.toInt() ?? 0,
      distHome: (json['dist_home'] as num?)?.toDouble() ?? 0.0,
      maxDistM: (json['max_dist_m'] as num?)?.toDouble() ?? 100.0,
      limitEnabled: json['limit_enabled'] as bool? ?? true,
      limitTriggered: json['limit_triggered'] as bool? ?? false,
      fwVer: json['fw_ver'] as String? ?? '1.0.0',
      chip: (json['chip'] as String? ?? 'esp32').toLowerCase(),
      variant: json['variant'] as String? ?? 'ESP32',
      chipRev: (json['rev'] as num?)?.toInt() ?? 0,
      flashMb: (json['flash_mb'] as num?)?.toInt() ?? 4,
      imuOk: json['imu_ok'] as bool? ?? true,
      gpsOk: json['gps_ok'] as bool? ?? true,
      battOk: json['batt_ok'] as bool? ?? true,
      tempOk: json['temp_ok'] as bool? ?? true,
      turbOk: json['turb_ok'] as bool? ?? true,
      sensorErr: json['sensor_err'] as String? ?? 'NONE',
      displayDriver: json['display_driver'] as String? ?? 'none',
      displayProfile: json['display_profile'] as String? ?? 'auto',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'lat': lat,
      'lng': lng,
      'gps_fix': gpsFix,
      'yaw': yaw,
      'speed': speed,
      'turbidity': turbidity,
      'battery_pct': batteryPct,
      'battery_v': batteryV,
      'driver_temp': driverTemp,
      'thermal_throttle': thermalThrottle,
      'headlights': headlights,
      'brakelights': brakelights,
      'conveyor': conveyor,
      'mode': mode,
      'drifting': drifting,
      'jam_clearing': jamClearing,
      'trim_l': trimL,
      'trim_r': trimR,
      'timestamp': timestamp.toIso8601String(),
      'rth_seq': rthSeq,
      'rth_stage': rthStage,
      'rth_wp_idx': rthWpIdx,
      'rth_wp_total': rthWpTotal,
      'dist_home': distHome,
      'max_dist_m': maxDistM,
      'limit_enabled': limitEnabled,
      'limit_triggered': limitTriggered,
      'fw_ver': fwVer,
      'chip': chip,
      'variant': variant,
      'rev': chipRev,
      'flash_mb': flashMb,
      'imu_ok': imuOk,
      'gps_ok': gpsOk,
      'batt_ok': battOk,
      'temp_ok': tempOk,
      'turb_ok': turbOk,
      'sensor_err': sensorErr,
      'display_driver': displayDriver,
      'display_profile': displayProfile,
    };
  }

  TelemetryData copyWith({
    double? lat,
    double? lng,
    bool? gpsFix,
    double? yaw,
    double? speed,
    double? turbidity,
    double? batteryPct,
    double? batteryV,
    double? driverTemp,
    bool? thermalThrottle,
    bool? headlights,
    bool? brakelights,
    int? conveyor,
    String? mode,
    bool? drifting,
    bool? jamClearing,
    double? trimL,
    double? trimR,
    DateTime? timestamp,
    int? rthSeq,
    String? rthStage,
    int? rthWpIdx,
    int? rthWpTotal,
    double? distHome,
    double? maxDistM,
    bool? limitEnabled,
    bool? limitTriggered,
    String? fwVer,
    String? chip,
    String? variant,
    int? chipRev,
    int? flashMb,
    bool? imuOk,
    bool? gpsOk,
    bool? battOk,
    bool? tempOk,
    bool? turbOk,
    String? sensorErr,
    String? displayDriver,
    String? displayProfile,
  }) {
    return TelemetryData(
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      gpsFix: gpsFix ?? this.gpsFix,
      yaw: yaw ?? this.yaw,
      speed: speed ?? this.speed,
      turbidity: turbidity ?? this.turbidity,
      batteryPct: batteryPct ?? this.batteryPct,
      batteryV: batteryV ?? this.batteryV,
      driverTemp: driverTemp ?? this.driverTemp,
      thermalThrottle: thermalThrottle ?? this.thermalThrottle,
      headlights: headlights ?? this.headlights,
      brakelights: brakelights ?? this.brakelights,
      conveyor: conveyor ?? this.conveyor,
      mode: mode ?? this.mode,
      drifting: drifting ?? this.drifting,
      jamClearing: jamClearing ?? this.jamClearing,
      trimL: trimL ?? this.trimL,
      trimR: trimR ?? this.trimR,
      timestamp: timestamp ?? this.timestamp,
      rthSeq: rthSeq ?? this.rthSeq,
      rthStage: rthStage ?? this.rthStage,
      rthWpIdx: rthWpIdx ?? this.rthWpIdx,
      rthWpTotal: rthWpTotal ?? this.rthWpTotal,
      distHome: distHome ?? this.distHome,
      maxDistM: maxDistM ?? this.maxDistM,
      limitEnabled: limitEnabled ?? this.limitEnabled,
      limitTriggered: limitTriggered ?? this.limitTriggered,
      fwVer: fwVer ?? this.fwVer,
      chip: chip ?? this.chip,
      variant: variant ?? this.variant,
      chipRev: chipRev ?? this.chipRev,
      flashMb: flashMb ?? this.flashMb,
      imuOk: imuOk ?? this.imuOk,
      gpsOk: gpsOk ?? this.gpsOk,
      battOk: battOk ?? this.battOk,
      tempOk: tempOk ?? this.tempOk,
      turbOk: turbOk ?? this.turbOk,
      sensorErr: sensorErr ?? this.sensorErr,
      displayDriver: displayDriver ?? this.displayDriver,
      displayProfile: displayProfile ?? this.displayProfile,
    );
  }

  // Estimated operational runtime remaining based on 100% = 90 minutes full run
  int get estimatedMinutesRemaining {
    final pct = batteryPct.clamp(0.0, 100.0);
    return ((pct / 100.0) * 90.0).round();
  }

  // Estimated range in meters at 0.8 m/s average cruise speed
  double get estimatedRangeMeters {
    final seconds = estimatedMinutesRemaining * 60.0;
    return seconds * 0.75; // ~0.75 m/s typical cruise speed
  }
}
