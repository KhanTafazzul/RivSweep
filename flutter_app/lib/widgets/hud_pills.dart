import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../screens/connection_page.dart';
import '../services/app_self_update_service.dart';
import '../services/github_release_service.dart';
import '../services/websocket_service.dart';
import 'app_update_dialog.dart';
import 'liquid_glass.dart';

/// Shared App Emblem + 'RivSweep GCS' label + Tappable Boat Name Rename Pill.
class HudBrandCluster extends StatelessWidget {
  final bool compact;

  const HudBrandCluster({super.key, this.compact = false});

  void _openRenameDialog(BuildContext context, BoatProvider boat) {
    final ctrl = TextEditingController(text: boat.boatName);
    showLiquidGlassDialog<void>(
      context: context,
      maxWidth: 390,
      accentColor: LiquidGlassTheme.accentCyanNav,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.directions_boat_outlined, color: LiquidGlassTheme.accentCyanNav, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'RENAME ACTIVE BOAT',
                  style: LiquidGlassTheme.cardTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiquidGlassInput(
            controller: ctrl,
            label: 'Boat Identity',
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(ctx).pop(),
                child: const Text('CANCEL', style: LiquidGlassTheme.buttonLabel),
              ),
              const SizedBox(width: 8),
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.24),
                borderColor: LiquidGlassTheme.accentCyanNav,
                onTap: () {
                  final nextName = ctrl.text.trim();
                  if (nextName.isNotEmpty) {
                    boat.setBoatName(nextName);
                    Navigator.of(ctx).pop();
                    LiquidGlassToast.show(
                      context,
                      'Active boat renamed to $nextName',
                      icon: Icons.badge_outlined,
                      accentColor: LiquidGlassTheme.accentCyanNav,
                    );
                  }
                },
                child: const Text(
                  'SAVE',
                  style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 26 : 34,
          height: compact ? 26 : 34,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(compact ? 7 : 9),
            border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.4),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.all(2),
          child: Image.asset('assets/logo/logo_white_bg.png', fit: BoxFit.contain),
        ),
        SizedBox(width: compact ? 6 : 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'RivSweep GCS',
              style: LiquidGlassTheme.appTitle.copyWith(fontSize: compact ? 12.5 : 14.5),
              overflow: TextOverflow.ellipsis,
            ),
            if (!compact)
              const Text(
                'AUTONOMOUS CATAMARAN',
                style: TextStyle(
                  color: LiquidGlassTheme.textSecondary,
                  fontWeight: FontWeight.bold,
                  fontSize: 8.0,
                  letterSpacing: 0.7,
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        const SizedBox(width: 8),
        LiquidGlassButton(
          height: compact ? 30 : 34,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 4),
          borderColor: Colors.white.withOpacity(0.28),
          tooltip: 'Tap to rename boat (${boat.boatName})',
          onTap: () => _openRenameDialog(context, boat),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.directions_boat_outlined, size: compact ? 12 : 14, color: LiquidGlassTheme.accentCyanNav),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 72 : 110),
                child: Text(
                  boat.boatName,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Direct 1-Click Connect Pill (`1-CLICK CONNECT`, `CONNECTING...`, `CONNECTED • WI-FI / USB`)
/// paired with an adjacent `⚙` Gear Orb to open Connection Settings.
class HudConnectionPill extends StatelessWidget {
  final bool compact;

  const HudConnectionPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final status = boat.connectionStatus;
    final isDemo = boat.isDemoMode;
    final isConnecting = boat.isOneClickConnecting || status == ConnectionStatus.connecting;

    Color border;
    Color dotColor;
    String label;
    IconData iconData = Icons.wifi_rounded;
    bool showSpinner = false;

    if (isDemo) {
      border = LiquidGlassTheme.accentDemoPurple;
      dotColor = LiquidGlassTheme.accentDemoPurple;
      iconData = Icons.smart_toy_outlined;
      label = compact ? 'DEMO' : 'Demo • ${boat.boatName}';
    } else if (boat.isConnected) {
      border = LiquidGlassTheme.accentRiverOlive;
      dotColor = LiquidGlassTheme.accentRiverOlive;
      iconData = Icons.wifi_rounded;
      label = compact
          ? 'WI-FI ${boat.latencyMs}ms'
          : 'CONNECTED • WI-FI (${boat.latencyMs}ms) • ${boat.boatName}';
    } else if (boat.isUsbConnected) {
      border = LiquidGlassTheme.accentCyanNav;
      dotColor = LiquidGlassTheme.accentCyanNav;
      iconData = Icons.usb_rounded;
      label = compact ? 'USB LINK' : 'CONNECTED • USB • ${boat.boatName}';
    } else if (isConnecting) {
      border = LiquidGlassTheme.accentAmberWarn;
      dotColor = LiquidGlassTheme.accentAmberWarn;
      label = compact ? 'LINKING...' : 'CONNECTING...';
      showSpinner = true;
    } else {
      border = LiquidGlassTheme.accentCyanNav;
      dotColor = LiquidGlassTheme.accentCyanNav;
      iconData = Icons.bolt_rounded;
      label = compact ? 'CONNECT' : '1-CLICK CONNECT';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidGlassButton(
          height: compact ? 30 : 36,
          onTap: () {
            if (boat.isConnected || boat.isUsbConnected || isDemo) {
              ConnectionPage.open(context);
            } else {
              boat.connectOneClick();
            }
          },
          backgroundColor: (!boat.hasLiveFeed && !isConnecting)
              ? LiquidGlassTheme.accentCyanNav.withOpacity(0.18)
              : null,
          borderColor: border,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 4),
          tooltip: boat.hasLiveFeed
              ? 'Open Connection Settings'
              : '1-Click Connect via USB Serial & Boat Wi-Fi',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSpinner)
                SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(strokeWidth: 2, color: dotColor),
                )
              else ...[
                Icon(iconData, size: compact ? 13 : 14, color: dotColor),
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                    boxShadow: [BoxShadow(color: dotColor.withOpacity(0.6), blurRadius: 4)],
                  ),
                ),
              ],
              const SizedBox(width: 5),
              Text(
                label,
                style: LiquidGlassTheme.telemetryReadout.copyWith(
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        LiquidGlassOrb(
          size: compact ? 30 : 36,
          accentColor: border.withOpacity(0.75),
          tooltip: 'Connection Settings',
          onTap: () => ConnectionPage.open(context),
          child: Icon(
            Icons.settings_rounded,
            size: compact ? 14 : 16,
            color: LiquidGlassTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// Home-Screen-Only 100m Safety Limit Pill (`100m Limit: ON / OFF`).
class HudMaxLimitPill extends StatelessWidget {
  final bool compact;

  const HudMaxLimitPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final isEnabled = mission.isMaxLimitEnabled;
    final col = isEnabled ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted;

    return LiquidGlassButton(
      height: compact ? 30 : 36,
      onTap: () => mission.setMaxLimitEnabled(!isEnabled, boat),
      borderColor: isEnabled ? LiquidGlassTheme.accentAmberWarn : Colors.white24,
      backgroundColor: isEnabled ? LiquidGlassTheme.accentAmberWarn.withOpacity(0.18) : null,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isEnabled ? Icons.shield : Icons.shield_outlined, size: compact ? 12 : 14, color: col),
          const SizedBox(width: 4),
          Text(
            compact
                ? (isEnabled ? '100m ON' : '100m OFF')
                : (isEnabled ? '100m Limit: ON' : '100m Limit: OFF'),
            style: TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              fontWeight: FontWeight.bold,
              color: col,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Live Update Pill displayed in Android & Windows HUD whenever a newer GitHub Release is available.
class HudAppUpdatePill extends StatelessWidget {
  final bool compact;

  const HudAppUpdatePill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GithubRelease?>(
      valueListenable: AppSelfUpdateService.instance.availableUpdateNotifier,
      builder: (context, release, _) {
        if (release == null) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(left: compact ? 4 : 6),
          child: LiquidGlassButton(
            height: compact ? 30 : 36,
            backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.24),
            borderColor: LiquidGlassTheme.accentRiverOlive,
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 4),
            tooltip: 'New RivSweep GCS v${release.cleanVersion} ready — tap for 1-click update',
            onTap: () => AppUpdateDialog.showUpdateModal(context, release),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.system_update_rounded,
                  size: compact ? 13 : 15,
                  color: LiquidGlassTheme.accentRiverOlive,
                ),
                const SizedBox(width: 4),
                Text(
                  compact ? 'UPDATE v${release.cleanVersion}' : 'UPDATE v${release.cleanVersion}',
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 10.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Compact Tabular Telemetry Pills Row (Battery %, Temp °C, Turbidity NTU, GPS Fix, Mode).
class HudTelemetryRow extends StatelessWidget {
  final bool compact;

  const HudTelemetryRow({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final telemetry = boat.telemetry;
    final hasLive = boat.hasLiveFeed;

    final String batteryText = hasLive
        ? (compact
            ? '${telemetry.batteryPct.toStringAsFixed(0)}%'
            : '${telemetry.batteryPct.toStringAsFixed(0)}% (${telemetry.estimatedMinutesRemaining}m)')
        : '--%';
    final String tempText = hasLive ? '${telemetry.driverTemp.toStringAsFixed(1)}°C' : '--.-°C';
    final String turbText = hasLive ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '-- NTU';
    final String gpsText = hasLive ? (telemetry.gpsFix ? 'FIX' : 'NO FIX') : 'NO LINK';
    final String modeText = hasLive ? telemetry.mode : 'OFFLINE';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidGlassTelemetryCapsule(
          icon: Icons.battery_charging_full,
          label: 'BATTERY',
          value: batteryText,
          height: compact ? 30 : 36,
          accentColor: hasLive ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
        ),
        SizedBox(width: compact ? 4 : 6),
        LiquidGlassTelemetryCapsule(
          icon: Icons.thermostat,
          label: 'TEMP',
          value: tempText,
          height: compact ? 30 : 36,
          isAlert: hasLive && telemetry.driverTemp > 70.0,
          accentColor: hasLive ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted,
        ),
        SizedBox(width: compact ? 4 : 6),
        LiquidGlassTelemetryCapsule(
          icon: Icons.water_drop,
          label: 'TURBIDITY',
          value: turbText,
          height: compact ? 30 : 36,
          accentColor: hasLive ? LiquidGlassTheme.accentCyanNav : LiquidGlassTheme.textMuted,
        ),
        SizedBox(width: compact ? 4 : 6),
        LiquidGlassTelemetryCapsule(
          icon: Icons.gps_fixed,
          label: 'GPS FIX',
          value: gpsText,
          height: compact ? 30 : 36,
          accentColor: hasLive && telemetry.gpsFix ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
        ),
        SizedBox(width: compact ? 4 : 6),
        _HudModePill(mode: modeText, height: compact ? 30 : 36),
      ],
    );
  }
}

class _HudModePill extends StatelessWidget {
  final String mode;
  final double height;

  const _HudModePill({required this.mode, required this.height});

  @override
  Widget build(BuildContext context) {
    Color col = LiquidGlassTheme.textMuted;
    switch (mode) {
      case 'MANUAL':
        col = LiquidGlassTheme.accentRiverOlive;
        break;
      case 'GOTO':
        col = LiquidGlassTheme.accentCyanNav;
        break;
      case 'ANCHOR':
      case 'LOITER':
        col = LiquidGlassTheme.accentAmberWarn;
        break;
      case 'RTH':
        col = LiquidGlassTheme.accentCyanNav;
        break;
      case 'STOP':
        col = LiquidGlassTheme.accentCoralDanger;
        break;
    }

    return Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: col.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: col.withOpacity(0.8), width: 1.0),
      ),
      alignment: Alignment.center,
      child: Text(
        mode,
        style: TextStyle(
          fontSize: 10.5,
          height: 1.1,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: col,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Shared Sliding Liquid Glass Safety Alert Banner
class HudSafetyAlertBanner extends StatelessWidget {
  final double top;
  final double left;
  final double right;

  const HudSafetyAlertBanner({
    super.key,
    required this.top,
    required this.left,
    required this.right,
  });

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final telemetry = boat.telemetry;

    String? alertText;
    Color alertColor = LiquidGlassTheme.accentCoralDanger;
    IconData alertIcon = Icons.warning_rounded;

    final bool isRealGeofenceBreach = boat.hasLiveFeed &&
        mission.geofenceArmed &&
        mission.geofencePolygon.length >= 3 &&
        mission.geofenceBreached;

    if (isRealGeofenceBreach) {
      alertText = 'GEOFENCE BREACHED — AUTO-RTH TRIGGERED';
      alertColor = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.security_update_warning;
    } else if (telemetry.mode == 'LOITER') {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s before RTH)';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.signal_wifi_bad;
    } else if (telemetry.thermalThrottle) {
      alertText = 'BTS7960 THERMAL THROTTLE (>70°C — PWM CAPPED AT 150)';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.thermostat;
    } else if (telemetry.jamClearing) {
      alertText = 'DEBRIS JAM DETECTED — AUTO-REVERSE CLEARING';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.replay;
    } else if (mission.pnrWarningActive) {
      alertText = 'POINT OF NO RETURN REACHED — RETURN HOME RECOMMENDED NOW';
      alertColor = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.battery_alert;
    }

    if (alertText == null) return const SizedBox.shrink();

    return Positioned(
      top: top,
      left: left,
      right: right,
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.frostedSheet,
        borderRadius: BorderRadius.circular(16),
        tintColor: alertColor.withOpacity(0.28),
        accentColor: alertColor,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(alertIcon, color: Colors.white, size: 17),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                alertText,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  letterSpacing: 0.4,
                  shadows: LiquidGlassTheme.glassTextShadow,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
