import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../services/websocket_service.dart';
import 'connection_modal.dart';

class ConnectionPillButton extends StatelessWidget {
  final double height;

  const ConnectionPillButton({
    super.key,
    this.height = 40.0,
  });

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final status = boat.connectionStatus;
    final isDemo = boat.isDemoMode;

    Color bg;
    Color border;
    Color dotColor;
    String label;
    IconData iconData = Icons.wifi;
    bool showSpinner = false;

    if (isDemo) {
      bg = const Color(0xFF281C30);
      border = const Color(0xFFBA68C8);
      dotColor = const Color(0xFFBA68C8);
      iconData = Icons.smart_toy_outlined;
      label = 'DEMO MODE';
    } else if (status == ConnectionStatus.connected) {
      bg = const Color(0xFF16251B);
      border = const Color(0xFF7FA688);
      dotColor = const Color(0xFF69F0AE);
      label = 'CONNECTED • ${boat.latencyMs}ms';
    } else if (status == ConnectionStatus.connecting) {
      bg = const Color(0xFF2E2416);
      border = const Color(0xFFFFB74D);
      dotColor = const Color(0xFFFFB74D);
      label = 'CONNECTING...';
      showSpinner = true;
    } else {
      bg = const Color(0xFF26191B);
      border = const Color(0xFFD94444);
      dotColor = const Color(0xFFD94444);
      label = 'WIFI / CONNECT';
    }

    return InkWell(
      onTap: () => ConnectionModal.show(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              offset: const Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showSpinner) ...[
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: dotColor),
              ),
            ] else ...[
              Icon(iconData, size: 16, color: dotColor),
              const SizedBox(width: 8),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                  boxShadow: [
                    BoxShadow(color: dotColor.withOpacity(0.6), blurRadius: 4, spreadRadius: 1),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: Colors.white,
                fontFamily: status == ConnectionStatus.connected ? 'monospace' : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TelemetryChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;
  final bool isAlert;
  final double height;

  const TelemetryChip({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accentColor = const Color(0xFF7FA688),
    this.isAlert = false,
    this.height = 40.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: isAlert ? const Color(0xFF331616) : const Color(0xFF181C20),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: isAlert ? const Color(0xFFD94444) : const Color(0xFF252B32),
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: isAlert ? const Color(0xFFFF5252) : accentColor,
          ),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: isAlert ? const Color(0xFFFFAB91) : const Color(0xFF8E959E),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: isAlert ? const Color(0xFFFF5252) : Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ModeBadge extends StatelessWidget {
  final String mode;
  final double height;

  const ModeBadge({
    super.key,
    required this.mode,
    this.height = 40.0,
  });

  @override
  Widget build(BuildContext context) {
    Color bg = const Color(0xFF252B32);
    Color textCol = const Color(0xFF8E959E);

    switch (mode) {
      case 'OFFLINE':
        bg = const Color(0xFF202428);
        textCol = const Color(0xFF8E959E);
        break;
      case 'MANUAL':
        bg = const Color(0xFF16251B);
        textCol = const Color(0xFF7FA688);
        break;
      case 'GOTO':
        bg = const Color(0xFF142938);
        textCol = const Color(0xFF4DD0E1);
        break;
      case 'ANCHOR':
        bg = const Color(0xFF2E2416);
        textCol = const Color(0xFFFFB74D);
        break;
      case 'RTH':
        bg = const Color(0xFF331A28);
        textCol = const Color(0xFFFF80AB);
        break;
      case 'LOITER':
        bg = const Color(0xFF332014);
        textCol = const Color(0xFFFFAB40);
        break;
      case 'STOP':
        bg = const Color(0xFF381515);
        textCol = const Color(0xFFFF5252);
        break;
    }

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: textCol.withOpacity(0.7), width: 1.2),
      ),
      alignment: Alignment.center,
      child: Text(
        mode,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: textCol,
        ),
      ),
    );
  }
}

class MaxLimitPillButton extends StatelessWidget {
  final double height;
  final bool compact;

  const MaxLimitPillButton({
    super.key,
    this.height = 40.0,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final isEnabled = mission.isMaxLimitEnabled;

    final bg = isEnabled ? const Color(0xFF332014) : const Color(0xFF1A1D22);
    final border = isEnabled ? const Color(0xFFFF7043) : const Color(0xFF353C46);
    final textCol = isEnabled ? const Color(0xFFFFAB91) : const Color(0xFF8E959E);
    final icon = isEnabled ? Icons.shield : Icons.shield_outlined;

    return InkWell(
      onTap: () {
        mission.setMaxLimitEnabled(!isEnabled, boat);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 14 : 16, color: textCol),
            const SizedBox(width: 6),
            Text(
              compact
                  ? (isEnabled ? '100m ON' : '100m OFF')
                  : (isEnabled ? '100m LIMIT: ON' : '100m LIMIT: OFF'),
              style: TextStyle(
                fontSize: compact ? 10.5 : 12,
                fontWeight: FontWeight.bold,
                color: textCol,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AlertBanner extends StatelessWidget {
  const AlertBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;

    String? alertText;
    Color alertBg = const Color(0xFFD94444);
    IconData alertIcon = Icons.warning_rounded;

    if (mission.geofenceBreached) {
      alertText = 'GEOFENCE BREACHED — AUTO-RTH ACTIVE';
      alertBg = const Color(0xFFD94444);
      alertIcon = Icons.security_update_warning;
    } else if (telemetry.mode == 'LOITER') {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s remaining before RTH)';
      alertBg = const Color(0xFFE65100);
      alertIcon = Icons.signal_wifi_bad;
    } else if (telemetry.thermalThrottle) {
      alertText = 'BTS7960 THERMAL THROTTLE (>70°C — PWM CAPPED AT 150)';
      alertBg = const Color(0xFFE65100);
      alertIcon = Icons.thermostat;
    } else if (telemetry.jamClearing) {
      alertText = 'DEBRIS JAM DETECTED — AUTO-REVERSE CLEARING ACTIVE';
      alertBg = const Color(0xFFF57C00);
      alertIcon = Icons.replay;
    } else if (mission.pnrWarningActive) {
      alertText = 'POINT OF NO RETURN REACHED — RETURN HOME RECOMMENDED NOW';
      alertBg = const Color(0xFFD94444);
      alertIcon = Icons.battery_alert;
    }

    if (alertText == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: alertBg,
        boxShadow: const [
          BoxShadow(color: Colors.black45, offset: Offset(0, 3), blurRadius: 6),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(alertIcon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Text(
            alertText,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}
