import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../screens/connection_page.dart';
import '../services/app_self_update_service.dart';
import '../services/github_release_service.dart';
import '../services/websocket_service.dart';
import '../theme/rivsweep_theme.dart';
import 'app_update_dialog.dart';
import 'liquid_glass.dart';

/// App emblem, title ('RivSweep GCS'), and single tappable Boat chip (H1, R1-R3).
class HudBrandCluster extends StatelessWidget {
  final bool compact;

  const HudBrandCluster({super.key, this.compact = false});

  void _openRenameDialog(BuildContext context, BoatProvider boat) {
    final p = RivSweepTheme.of(context);
    final ctrl = TextEditingController(text: boat.boatName);
    showLiquidGlassDialog<void>(
      context: context,
      maxWidth: 400,
      accentColor: p.infoBlue,
      builder: (ctx) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: ctrl,
        builder: (context, val, _) {
          final raw = val.text;
          final hasEdgeSpaces = raw != raw.trim();
          final isTooLong = raw.length > 24;
          final isEmpty = raw.trim().isEmpty;
          final isUnchanged = raw.trim() == boat.boatName.trim();
          final isValid = !hasEdgeSpaces && !isTooLong && !isEmpty && !isUnchanged;

          String? errorMsg;
          if (hasEdgeSpaces) {
            errorMsg = 'Remove leading or trailing spaces';
          } else if (isEmpty) {
            errorMsg = 'Enter 1 to 24 characters';
          } else if (isTooLong) {
            errorMsg = 'Maximum 24 characters';
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.directions_boat_outlined, color: p.infoBlue, size: 20),
                  const SizedBox(width: RivSweepTheme.space8),
                  Expanded(
                    child: Text(
                      'Rename boat',
                      style: p.titleScreen,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: RivSweepTheme.space12),
              LiquidGlassInput(
                controller: ctrl,
                label: 'Boat name',
                maxLength: 24,
                helperText: errorMsg ?? 'Saved to the boat\'s memory. Applies after you connect.',
              ),
              const SizedBox(height: RivSweepTheme.space16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LiquidGlassButton(
                    height: RivSweepTheme.minTouchTarget,
                    borderRadius: RivSweepTheme.borderControl,
                    onTap: () => Navigator.of(ctx).pop(),
                    child: Text('Cancel', style: p.button),
                  ),
                  const SizedBox(width: RivSweepTheme.space8),
                  LiquidGlassButton(
                    height: RivSweepTheme.minTouchTarget,
                    borderRadius: RivSweepTheme.borderControl,
                    isDisabled: !isValid,
                    backgroundColor: p.infoBlueFill,
                    borderColor: p.infoBlue,
                    onTap: isValid
                        ? () {
                            final nextName = raw.trim();
                            boat.setBoatName(nextName);
                            Navigator.of(ctx).pop();
                            LiquidGlassToast.show(
                              context,
                              'Boat name saved as $nextName',
                              icon: Icons.badge_outlined,
                              accentColor: p.infoBlue,
                            );
                          }
                        : null,
                    child: Text(
                      'Save',
                      style: p.button.copyWith(
                        color: isValid ? p.infoBlueText : p.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final p = RivSweepTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 30 : 34,
          height: compact ? 30 : 34,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: RivSweepTheme.borderControl,
            border: Border.all(color: p.rimLightEdge, width: 1.0),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.all(2),
          child: Image.asset('assets/logo/logo_white_bg.png', fit: BoxFit.contain),
        ),
        const SizedBox(width: RivSweepTheme.space8),
        Text(
          'RivSweep GCS',
          style: p.button.copyWith(color: p.textPrimary),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(width: RivSweepTheme.space8),
        LiquidGlassButton(
          height: 36,
          padding: const EdgeInsets.symmetric(
            horizontal: RivSweepTheme.space12,
            vertical: RivSweepTheme.space4,
          ),
          borderColor: p.infoBlue,
          backgroundColor: p.infoBlueFill,
          tooltip: 'Tap to rename ${boat.boatName}',
          onTap: () => _openRenameDialog(context, boat),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.directions_boat_outlined, size: 16, color: p.infoBlue),
              const SizedBox(width: RivSweepTheme.space8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  boat.boatName,
                  style: p.pill.copyWith(color: p.infoBlueText),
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

/// Single Connection Chip driven by state machine B1 (H1, H2, T0.4),
/// paired with ARM status badge and Settings trigger.
class HudConnectionPill extends StatelessWidget {
  final bool compact;

  const HudConnectionPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final p = RivSweepTheme.of(context);
    final status = boat.connectionStatus;
    final isDemo = boat.isDemoMode;
    final isSearching = status == ConnectionStatus.searching;
    final isConnecting = status == ConnectionStatus.connecting;

    RivSemanticTone tone;
    String label;
    IconData iconData = Icons.wifi_rounded;
    bool showSpinner = false;

    if (isDemo) {
      tone = RivSemanticTone.infoBlue;
      iconData = Icons.play_circle_outline_rounded;
      label = 'Demo mode';
    } else if (boat.hasLiveFeed && (boat.isConnected || boat.isUsbConnected)) {
      tone = RivSemanticTone.safeGreen;
      iconData = boat.isUsbConnected ? Icons.usb_rounded : Icons.wifi_rounded;
      label = 'Connected';
    } else if (isSearching) {
      tone = RivSemanticTone.warnAmber;
      label = 'Searching';
      showSpinner = true;
    } else if (isConnecting) {
      tone = RivSemanticTone.infoBlue;
      label = 'Connecting';
      showSpinner = true;
    } else if (status == ConnectionStatus.lost) {
      tone = RivSemanticTone.faultRed;
      iconData = Icons.signal_wifi_bad_rounded;
      label = 'Link lost';
    } else {
      tone = RivSemanticTone.neutralGrey;
      iconData = Icons.wifi_off_rounded;
      label = 'Disconnected';
    }

    final borderCol = p.accentFor(tone);
    final fillCol = p.fillFor(tone);
    final textCol = p.onFillTextFor(tone);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidGlassButton(
          height: 36,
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
                        accentColor: p.warnAmber,
                      );
                    }
                  }
                },
          backgroundColor: fillCol,
          borderColor: borderCol,
          padding: const EdgeInsets.symmetric(
            horizontal: RivSweepTheme.space12,
            vertical: RivSweepTheme.space4,
          ),
          tooltip: boat.hasLiveFeed
              ? 'Open Connection Settings'
              : 'Check boat Wi-Fi SSID and connect',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSpinner)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2, color: borderCol),
                )
              else ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: borderCol),
                ),
                const SizedBox(width: RivSweepTheme.space8),
                Icon(iconData, size: 16, color: borderCol),
              ],
              const SizedBox(width: RivSweepTheme.space8),
              Text(label, style: p.pill.copyWith(color: textCol)),
            ],
          ),
        ),
        const SizedBox(width: RivSweepTheme.space8),
        // Persistent ARM / DISARM status badge (A2, T0.4: Green armed, Grey disarmed)
        LiquidGlassButton(
          height: 36,
          isDisabled: !boat.hasLiveFeed,
          borderColor: boat.isArmed ? p.safeGreen : p.neutralGrey,
          backgroundColor: boat.isArmed ? p.safeGreenFill : p.neutralGreyFill,
          padding: const EdgeInsets.symmetric(
            horizontal: RivSweepTheme.space12,
            vertical: RivSweepTheme.space4,
          ),
          tooltip: !boat.hasLiveFeed
              ? (boat.controlDisabledReason ?? 'Not connected')
              : (boat.isArmed
                  ? 'Motors armed — tap to disarm'
                  : 'Motors disarmed — tap to arm propulsion'),
          onTap: !boat.hasLiveFeed
              ? null
              : () => boat.isArmed ? boat.disarm(reason: 'HUD toggle') : boat.arm(),
          child: Text(
            boat.isArmed ? 'Armed' : 'Disarmed',
            style: p.pill.copyWith(
              color: boat.isArmed ? p.safeGreenText : p.neutralGreyText,
            ),
          ),
        ),
        if (isDemo) ...[
          const SizedBox(width: RivSweepTheme.space8),
          LiquidGlassButton(
            height: 36,
            borderColor: p.warnAmber,
            backgroundColor: p.warnAmberFill,
            padding: const EdgeInsets.symmetric(
              horizontal: RivSweepTheme.space12,
              vertical: RivSweepTheme.space4,
            ),
            tooltip: 'Simulated demo telemetry active — tap to exit Demo Mode',
            onTap: () => boat.toggleDemoMode(false),
            child: Text('Exit demo', style: p.pill.copyWith(color: p.warnAmberText)),
          ),
        ],
        const SizedBox(width: RivSweepTheme.space8),
        LiquidGlassOrb(
          size: 36,
          accentColor: p.infoBlue,
          tooltip: 'Connection and Operator Settings',
          semanticLabel: 'Open Connection and Operator Settings',
          onTap: () => ConnectionPage.open(context),
          child: Icon(Icons.settings_rounded, size: 18, color: p.textPrimary),
        ),
      ],
    );
  }
}

/// Home-Screen-Only 100 m Geofence Pill ('Geofence 100 m', Green on / Grey off — H3).
class HudMaxLimitPill extends StatelessWidget {
  final bool compact;

  const HudMaxLimitPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final p = RivSweepTheme.of(context);
    final isEnabled = mission.isMaxLimitEnabled;
    final tone = isEnabled ? RivSemanticTone.safeGreen : RivSemanticTone.neutralGrey;

    return LiquidGlassButton(
      height: 36,
      tooltip: 'Geofence 100 m: keeps RivSweep within 100 m of Home dock',
      onTap: () => mission.setMaxLimitEnabled(!isEnabled, boat),
      borderColor: p.accentFor(tone),
      backgroundColor: p.fillFor(tone),
      padding: const EdgeInsets.symmetric(
        horizontal: RivSweepTheme.space12,
        vertical: RivSweepTheme.space4,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isEnabled ? Icons.shield : Icons.shield_outlined,
            size: 16,
            color: p.accentFor(tone),
          ),
          const SizedBox(width: RivSweepTheme.space8),
          Text(
            'Geofence 100 m',
            style: p.pill.copyWith(color: p.onFillTextFor(tone)),
          ),
        ],
      ),
    );
  }
}

/// Live Update Pill displayed whenever a newer GitHub Release is available.
class HudAppUpdatePill extends StatelessWidget {
  final bool compact;

  const HudAppUpdatePill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    return ValueListenableBuilder<GithubRelease?>(
      valueListenable: AppSelfUpdateService.instance.availableUpdateNotifier,
      builder: (context, release, _) {
        if (release == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(left: RivSweepTheme.space8),
          child: LiquidGlassButton(
            height: 36,
            backgroundColor: p.warnAmberFill,
            borderColor: p.warnAmber,
            padding: const EdgeInsets.symmetric(
              horizontal: RivSweepTheme.space12,
              vertical: RivSweepTheme.space4,
            ),
            tooltip: 'RivSweep GCS v${release.cleanVersion} update available',
            onTap: () => AppUpdateDialog.showUpdateModal(context, release),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.system_update_rounded, size: 16, color: p.warnAmber),
                const SizedBox(width: RivSweepTheme.space4),
                Text(
                  'Update v${release.cleanVersion}',
                  style: p.pill.copyWith(color: p.warnAmberText),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tabular Telemetry Capsules (Battery, Temp, Turbidity, GPS) using H6 & H7.
class HudTelemetryRow extends StatelessWidget {
  final bool compact;

  const HudTelemetryRow({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final p = RivSweepTheme.of(context);
    final telemetry = boat.telemetry;
    final hasLive = boat.hasLiveFeed;

    final bool battKnown = hasLive && telemetry.battOk;
    final String batteryText =
        battKnown ? '${telemetry.batteryPct.toStringAsFixed(0)}%' : '—%';

    final bool tempKnown = hasLive && telemetry.tempOk;
    final String tempText =
        tempKnown ? '${telemetry.driverTemp.toStringAsFixed(1)}°C' : '—';

    final bool turbKnown = hasLive && telemetry.turbOk;
    final String turbText =
        turbKnown ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '—';

    final bool gpsKnown = hasLive && telemetry.gpsOk;
    final String gpsText =
        gpsKnown ? (telemetry.gpsFix ? 'Fix' : 'No fix') : '—';

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidGlassTelemetryCapsule(
            icon: Icons.battery_charging_full,
            label: 'Battery',
            value: batteryText,
            height: 44,
            isUnknown: !battKnown,
            isAlert: battKnown && telemetry.batteryPct <= 20.0,
            accentColor: battKnown ? p.safeGreen : p.neutralGrey,
          ),
          const SizedBox(width: RivSweepTheme.space8),
          LiquidGlassTelemetryCapsule(
            icon: Icons.thermostat,
            label: 'Temp',
            value: tempText,
            height: 44,
            isUnknown: !tempKnown,
            isAlert: tempKnown && telemetry.driverTemp > 70.0,
            accentColor: tempKnown
                ? (telemetry.driverTemp > 55.0 ? p.warnAmber : p.safeGreen)
                : p.neutralGrey,
          ),
          const SizedBox(width: RivSweepTheme.space8),
          LiquidGlassTelemetryCapsule(
            icon: Icons.water_drop,
            label: 'Turbidity',
            value: turbText,
            height: 44,
            isUnknown: !turbKnown,
            accentColor: turbKnown ? p.infoBlue : p.neutralGrey,
          ),
          const SizedBox(width: RivSweepTheme.space8),
          LiquidGlassTelemetryCapsule(
            icon: Icons.gps_fixed,
            label: 'GPS',
            value: gpsText,
            height: 44,
            isUnknown: !gpsKnown,
            accentColor: gpsKnown
                ? (telemetry.gpsFix ? p.safeGreen : p.warnAmber)
                : p.neutralGrey,
          ),
        ],
      ),
    );
  }
}

/// Shared Sliding Safety Alert Banner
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
    final p = RivSweepTheme.of(context);
    final telemetry = boat.telemetry;

    String? alertText;
    RivSemanticTone tone = RivSemanticTone.faultRed;
    IconData alertIcon = Icons.warning_rounded;

    final bool isRealGeofenceBreach = boat.hasLiveFeed &&
        mission.geofenceArmed &&
        mission.geofencePolygon.length >= 3 &&
        mission.geofenceBreached;

    if (isRealGeofenceBreach) {
      alertText = 'Geofence breached — returning home';
      tone = RivSemanticTone.faultRed;
      alertIcon = Icons.security_update_warning;
    } else if (boat.deadmanWarning != null) {
      alertText = boat.deadmanWarning;
      tone = RivSemanticTone.warnAmber;
      alertIcon = Icons.pan_tool_alt_rounded;
    } else if (telemetry.mode == 'LOITER' && boat.hasLiveFeed) {
      alertText = 'Signal lost — loiter hold (${boat.loiterSecondsLeft}s before return home)';
      tone = RivSemanticTone.warnAmber;
      alertIcon = Icons.signal_wifi_bad;
    } else if (boat.hasLiveFeed && telemetry.thermalThrottle) {
      alertText = 'Motor driver temp above 70°C — speed capped';
      tone = RivSemanticTone.warnAmber;
      alertIcon = Icons.thermostat;
    } else if (boat.hasLiveFeed && telemetry.jamClearing) {
      alertText = 'Debris jam detected — auto-reverse clearing';
      tone = RivSemanticTone.warnAmber;
      alertIcon = Icons.replay;
    } else if (boat.hasLiveFeed && mission.pnrWarningActive) {
      alertText = 'Point of No Return reached, return home now';
      tone = RivSemanticTone.faultRed;
      alertIcon = Icons.battery_alert;
    } else if (!boat.hasLiveFeed && (mission.pnrWarningActive || boat.hasReceivedTelemetry)) {
      alertText = 'Last known position, PNR not evaluated';
      tone = RivSemanticTone.neutralGrey;
      alertIcon = Icons.history_rounded;
    }

    if (alertText == null) return const SizedBox.shrink();

    return Positioned(
      top: top,
      left: left,
      right: right,
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.frostedSheet,
        borderRadius: RivSweepTheme.borderCard,
        tintColor: p.fillFor(tone),
        accentColor: p.accentFor(tone),
        padding: const EdgeInsets.symmetric(
          horizontal: RivSweepTheme.space16,
          vertical: RivSweepTheme.space8,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(alertIcon, color: p.onFillTextFor(tone), size: 18),
            const SizedBox(width: RivSweepTheme.space8),
            Expanded(
              child: Text(
                alertText,
                style: p.body.copyWith(
                  color: p.onFillTextFor(tone),
                  fontWeight: FontWeight.w500,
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
