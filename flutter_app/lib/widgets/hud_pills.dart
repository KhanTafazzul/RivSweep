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
    final isSearching = status == ConnectionStatus.searching;
    final isConnecting = status == ConnectionStatus.connecting;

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
    } else if (boat.hasLiveFeed && boat.isConnected) {
      border = LiquidGlassTheme.accentRiverOlive;
      dotColor = LiquidGlassTheme.accentRiverOlive;
      iconData = Icons.wifi_rounded;
      label = compact
          ? 'WI-FI ${boat.latencyMs}ms'
          : 'CONNECTED • WI-FI (${boat.latencyMs}ms) • ${boat.boatName}';
    } else if (boat.hasLiveFeed && boat.isUsbConnected) {
      border = LiquidGlassTheme.accentCyanNav;
      dotColor = LiquidGlassTheme.accentCyanNav;
      iconData = Icons.usb_rounded;
      label = compact ? 'USB LINK' : 'CONNECTED • USB • ${boat.boatName}';
    } else if (isSearching) {
      border = LiquidGlassTheme.accentCyanNav;
      dotColor = LiquidGlassTheme.accentCyanNav;
      label = compact ? 'SEARCHING' : 'SEARCHING...';
      showSpinner = true;
    } else if (isConnecting) {
      border = LiquidGlassTheme.accentAmberWarn;
      dotColor = LiquidGlassTheme.accentAmberWarn;
      label = compact ? 'LINKING...' : 'CONNECTING...';
      showSpinner = true;
    } else if (status == ConnectionStatus.lost) {
      border = LiquidGlassTheme.accentCoralDanger;
      dotColor = LiquidGlassTheme.accentCoralDanger;
      iconData = Icons.signal_wifi_bad_rounded;
      label = compact ? 'LOST' : 'LINK LOST • RETRY';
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
          onTap: (isSearching || isConnecting)
              ? null
              : () async {
                  if (boat.hasLiveFeed || isDemo) {
                    ConnectionPage.open(context);
                  } else {
                    final ok = await boat.connectOneClick();
                    if (!ok && context.mounted && boat.connectionError != null) {
                      LiquidGlassToast.show(
                        context,
                        boat.connectionError!,
                        icon: Icons.wifi_off_rounded,
                        accentColor: LiquidGlassTheme.accentAmberWarn,
                      );
                    }
                  }
                },
          backgroundColor: (!boat.hasLiveFeed && !isConnecting && !isSearching)
              ? LiquidGlassTheme.accentCyanNav.withOpacity(0.18)
              : null,
          borderColor: border,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 4),
          tooltip: boat.hasLiveFeed
              ? 'Open Connection Settings'
              : 'Detect Boat Wi-Fi SSID & Connect to RivSweep',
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
        // Persistent ARM / DISARM status indicator pill (Part A2)
        LiquidGlassButton(
          height: compact ? 30 : 36,
          isDisabled: !boat.hasLiveFeed,
          borderColor: boat.isArmed
              ? LiquidGlassTheme.accentAmberWarn
              : Colors.white30,
          backgroundColor: boat.isArmed
              ? LiquidGlassTheme.accentAmberWarn.withOpacity(0.24)
              : null,
          padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: 4),
          tooltip: !boat.hasLiveFeed
              ? (boat.controlDisabledReason ?? 'Not connected')
              : (boat.isArmed
                  ? 'Motors ARMED (auto-disarms after 60s idle or link loss) — Tap to Disarm'
                  : 'Motors DISARMED (0 thrust) — Tap to Arm propulsion'),
          onTap: !boat.hasLiveFeed
              ? null
              : () => boat.isArmed ? boat.disarm(reason: 'HUD toggle') : boat.arm(),
          child: Text(
            boat.isArmed ? 'ARMED' : 'DISARMED',
            style: TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              fontWeight: FontWeight.w900,
              color: boat.isArmed ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        // Demo Mode Header Toggle whenever simulated data is active (Part H2)
        if (isDemo) ...[
          const SizedBox(width: 4),
          LiquidGlassButton(
            height: compact ? 30 : 36,
            borderColor: LiquidGlassTheme.accentDemoPurple,
            backgroundColor: LiquidGlassTheme.accentDemoPurple.withOpacity(0.24),
            padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: 4),
            tooltip: 'Simulated demo telemetry active — tap to exit Demo Mode',
            onTap: () => boat.toggleDemoMode(false),
            child: Text(
              compact ? 'DEMO ON' : 'EXIT DEMO',
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                color: LiquidGlassTheme.accentDemoPurple,
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        LiquidGlassOrb(
          size: compact ? 30 : 36,
          accentColor: border.withOpacity(0.75),
          tooltip: 'Connection & Operator Settings',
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
      tooltip: '100 m Safety Geofence: limits RivSweep to 100 m from Home dock, auto-anchoring and readying Return-Home when reached.',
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
    final status = boat.connectionStatus;

    final String batteryText = !hasLive
        ? 'No data'
        : (!telemetry.battOk
            ? 'No sensor'
            : (compact
                ? '${telemetry.batteryPct.toStringAsFixed(0)}%'
                : '${telemetry.batteryPct.toStringAsFixed(0)}% (${telemetry.estimatedMinutesRemaining}m)'));
    final String tempText = !hasLive
        ? 'No data'
        : (!telemetry.tempOk ? 'No sensor' : '${telemetry.driverTemp.toStringAsFixed(1)}°C');
    final String turbText = !hasLive
        ? 'No data'
        : (!telemetry.turbOk ? 'No sensor' : '${telemetry.turbidity.toStringAsFixed(1)} NTU');
    final String gpsText = !hasLive
        ? (status == ConnectionStatus.lost ? 'LOST' : 'NO LINK')
        : (!telemetry.gpsOk ? 'NO GPS' : (telemetry.gpsFix ? 'FIX' : 'NO FIX'));
    final String modeText = hasLive
        ? telemetry.mode
        : (status == ConnectionStatus.lost
            ? 'LOST'
            : (status == ConnectionStatus.searching
                ? 'SEARCHING'
                : (status == ConnectionStatus.connecting ? 'CONNECTING' : 'OFFLINE')));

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
    } else if (boat.deadmanWarning != null) {
      alertText = boat.deadmanWarning;
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.pan_tool_alt_rounded;
    } else if (telemetry.mode == 'LOITER' && boat.hasLiveFeed) {
      alertText = 'SIGNAL LOST — LOITER HOLD (${boat.loiterSecondsLeft}s before RTH)';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.signal_wifi_bad;
    } else if (boat.hasLiveFeed && telemetry.thermalThrottle) {
      alertText = 'MOTOR DRIVER TEMP >70°C — SPEED CAPPED';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.thermostat;
    } else if (boat.hasLiveFeed && telemetry.jamClearing) {
      alertText = 'DEBRIS JAM DETECTED — AUTO-REVERSE CLEARING';
      alertColor = LiquidGlassTheme.accentAmberWarn;
      alertIcon = Icons.replay;
    } else if (boat.hasLiveFeed && mission.pnrWarningActive) {
      alertText = 'Point of No Return reached, return home now';
      alertColor = LiquidGlassTheme.accentCoralDanger;
      alertIcon = Icons.battery_alert;
    } else if (!boat.hasLiveFeed && (mission.pnrWarningActive || boat.hasReceivedTelemetry)) {
      // Stale / offline fallback note — never show live PNR alert on stale data (Part A4)
      alertText = 'Last known position, PNR not evaluated';
      alertColor = LiquidGlassTheme.textMuted;
      alertIcon = Icons.history_rounded;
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
