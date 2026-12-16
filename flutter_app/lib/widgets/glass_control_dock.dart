import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../screens/esp_firmware_center_page.dart';
import '../screens/operator_guide_page.dart';
import '../screens/rth_route_test_page.dart';
import '../services/database_service.dart';
import '../services/device_location_service.dart';
import '../theme/rivsweep_theme.dart';
import 'joystick_pad.dart';
import 'liquid_glass.dart';

enum _HomeSource { boatGps, deviceGps }

/// 4-Tab Water-Droplet Apple Liquid Glass Control Dock:
/// Tab 0: Drive (Safety-Gated Manual Piloting & Hardware)
/// Tab 1: Mission (Setup, Safety, Zones, Overlays)
/// Tab 2: Logs (Pre-Launch Readiness, Live Telemetry, Mission Log & Guide)
/// Tab 3: Firmware (Inline Firmware Center Panel)
class GlassControlDock extends StatefulWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final VoidCallback? onCloseInspector;
  final bool showSegmentedHeader;
  final ScrollController? scrollController;
  final bool compact;

  const GlassControlDock({
    super.key,
    required this.selectedTab,
    required this.onTabChanged,
    this.onCloseInspector,
    this.showSegmentedHeader = true,
    this.scrollController,
    this.compact = false,
  });

  @override
  State<GlassControlDock> createState() => _GlassControlDockState();
}

class _GlassControlDockState extends State<GlassControlDock> {
  List<Map<String, String>> _actionLogs = const [];
  bool _setupExpanded = true;
  bool _safetyExpanded = true;
  bool _zonesExpanded = true;
  bool _overlaysExpanded = false;
  _HomeSource _homeSource = _HomeSource.boatGps;

  @override
  void initState() {
    super.initState();
    _refreshLogs();
  }

  Future<void> _refreshLogs() async {
    final actions = await DatabaseService.instance.getOperatorActionLogs(limit: 40);
    if (mounted) {
      setState(() {
        _actionLogs = actions;
      });
    }
  }

  void _handleTabTap(int idx) {
    widget.onTabChanged(idx);
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final safeTab = widget.selectedTab.clamp(0, 3);

    return Column(
      children: [
        if (widget.showSegmentedHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: LiquidGlassSegmentedControl(
                    selectedIndex: safeTab,
                    items: const ['Drive', 'Mission', 'Logs', 'Firmware'],
                    icons: const [
                      Icons.gamepad_outlined,
                      Icons.alt_route_rounded,
                      Icons.analytics_outlined,
                      Icons.memory_rounded,
                    ],
                    onSelect: _handleTabTap,
                    height: widget.compact ? 42 : 44,
                    activeColor: p.infoBlue,
                  ),
                ),
                if (widget.onCloseInspector != null) ...[
                  const SizedBox(width: 8),
                  LiquidGlassOrb(
                    size: 36,
                    tooltip: 'Close Inspector',
                    onTap: widget.onCloseInspector,
                    child: Icon(Icons.close_rounded, size: 16, color: p.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          // L7: Hairline divider + subtle shadow below tab row so scrolled content separates cleanly
          Container(
            height: 1,
            decoration: BoxDecoration(
              color: p.hairlineDivider,
              boxShadow: [
                BoxShadow(
                  color: p.scrollShadow,
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
        ],
        Expanded(
          child: AnimatedSwitcher(
            duration: LiquidGlassTheme.regularMotion,
            switchInCurve: LiquidGlassTheme.springCurve,
            switchOutCurve: Curves.easeIn,
            child: KeyedSubtree(
              key: ValueKey<int>(safeTab),
              child: _buildSelectedTab(safeTab, boat, mission, p),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedTab(
    int index,
    BoatProvider boat,
    MissionProvider mission,
    RivSweepPalette p,
  ) {
    switch (index) {
      case 0:
        return _buildDriveTab(boat, mission, p);
      case 1:
        return _buildMissionTab(boat, mission, p);
      case 2:
        return _buildLogsTab(boat, mission, p);
      case 3:
      default:
        return _buildFirmwareLauncherTab();
    }
  }

  // ====================================================================
  // TAB 0: DRIVE (D1-D9, A1-A5)
  // ====================================================================
  Widget _buildDriveTab(BoatProvider boat, MissionProvider mission, RivSweepPalette p) {
    final isAnchorActive = boat.telemetry.mode == 'ANCHOR';
    final conveyorState = boat.telemetry.conveyor;
    final int conveyorIdx = conveyorState == -1 ? 0 : (conveyorState == 0 ? 1 : 2);
    final int headlightIdx = boat.headlightMode == 'AUTO' ? 0 : (boat.headlightMode == 'ON' ? 1 : 2);
    final bool liveControls = boat.areDriveControlsEnabled;
    final String disabledReason = boat.controlDisabledReason ?? 'Not connected';
    final bool armedAndLive = liveControls && boat.isArmed;
    final headingSol = boat.evaluateHeadingForBearing(0.0);

    // D3: Stop conveyor uses neutral styling; Running forward/reverse uses green
    final Color conveyorActiveColor = (liveControls && conveyorState != 0) ? p.safeGreen : p.neutralGrey;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        10,
        widget.compact ? 10 : 12,
        18,
      ),
      children: [
        // D6 (single-line offline Compass) + D9 (neutral DISARMED / green ARMED top card)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compass Card
              Expanded(
                flex: 12,
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
                  borderRadius: BorderRadius.circular(16),
                  accentColor: (liveControls && headingSol.isAvailable)
                      ? headingSol.stickColor
                      : p.neutralGrey,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: CustomPaint(
                          painter: _DriveCompassDialPainter(
                            headingDeg: headingSol.trueHeadingDeg,
                            needleColor: (liveControls && headingSol.isAvailable)
                                ? headingSol.stickColor
                                : p.neutralGreyText,
                            northTickColor: p.faultRed,
                            ringColor: p.rimLightEdge,
                            isLive: liveControls && headingSol.isAvailable,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'COMPASS',
                                    style: p.sectionLabel,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (liveControls)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: p.infoBlueFill,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      headingSol.activeSource,
                                      style: p.pill.copyWith(color: p.infoBlueText, fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            // D6: "—" for heading and single status line "Compass offline"
                            Text(
                              liveControls
                                  ? (headingSol.isAvailable ? headingSol.cardinalText : '—')
                                  : '—',
                              style: p.telemetryValue.copyWith(
                                color: (liveControls && headingSol.isAvailable)
                                    ? p.textPrimary
                                    : p.neutralGreyText,
                              ),
                              textAlign: TextAlign.left,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              liveControls
                                  ? (boat.telemetry.gpsOk
                                      ? '${boat.telemetry.speed.toStringAsFixed(2)} m/s'
                                      : 'Speed unavailable')
                                  : 'Compass offline',
                              style: p.secondary.copyWith(
                                color: liveControls ? p.textSecondary : p.neutralGreyText,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // D9: ARM / DISARM card at top of Drive panel (Neutral for Disarmed, Green for Armed)
              Expanded(
                flex: 9,
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  borderRadius: BorderRadius.circular(16),
                  accentColor: armedAndLive ? p.safeGreen : p.neutralGrey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            armedAndLive ? Icons.verified_user_rounded : Icons.lock_outline_rounded,
                            size: 16,
                            color: armedAndLive ? p.safeGreenText : p.neutralGreyText,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              armedAndLive ? 'Armed' : 'Disarmed',
                              style: p.pill.copyWith(
                                color: armedAndLive ? p.safeGreenText : p.neutralGreyText,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LiquidGlassButton(
                        height: 44,
                        borderRadius: BorderRadius.circular(10),
                        isDisabled: !liveControls,
                        borderColor: armedAndLive ? p.faultRed : p.safeGreen,
                        backgroundColor: armedAndLive ? p.faultRedFill : p.safeGreenFill,
                        tooltip: !liveControls
                            ? disabledReason
                            : (armedAndLive
                                ? 'Disarm motors immediately'
                                : 'Arm motors (auto-disarms after 60s idle or link loss)'),
                        onTap: !liveControls
                            ? null
                            : () {
                                if (armedAndLive) {
                                  boat.disarm(reason: 'Operator disarmed');
                                } else {
                                  boat.arm();
                                }
                                _refreshLogs();
                              },
                        child: Text(
                          armedAndLive ? 'Disarm' : 'Arm motors',
                          style: p.button,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        if (boat.deadmanWarning != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: p.faultRedFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.faultRed),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: p.faultRedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    boat.deadmanWarning!,
                    style: p.secondary.copyWith(color: p.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),

        // GROUP 1: Propulsion & Steering (D1, D2, D5, D7)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'PROPULSION & STEERING',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!liveControls) ...[
                    const SizedBox(width: 6),
                    Text(
                      disabledReason,
                      style: p.secondary.copyWith(color: p.neutralGreyText),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: LiquidGlassJoystick(
                  size: 136,
                  isDisabled: !armedAndLive,
                  disabledReason: !liveControls ? disabledReason : 'Arm motors first',
                  onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
                ),
              ),
              const SizedBox(height: 12),

              // D2: Motor PWM Output — "—" when not connected
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'MOTOR PWM OUTPUT',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    liveControls
                        ? 'L ${boat.leftMotorPwm}  |  R ${boat.rightMotorPwm}'
                        : '—',
                    style: p.telemetryValue.copyWith(
                      color: liveControls ? p.textPrimary : p.neutralGreyText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildPwmBar(p, 'L', liveControls ? boat.leftMotorPwm : null),
              const SizedBox(height: 6),
              _buildPwmBar(p, 'R', liveControls ? boat.rightMotorPwm : null),
              const SizedBox(height: 12),

              // D1 & T0.5: Max Speed Limiter
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      liveControls ? 'MAX SPEED LIMITER' : 'MAX SPEED LIMITER • $disabledReason',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    liveControls ? '${(boat.speedLimit * 100).round()}%' : '—',
                    style: p.telemetryValue.copyWith(
                      color: liveControls ? p.textPrimary : p.neutralGreyText,
                    ),
                  ),
                ],
              ),
              LiquidGlassSlider(
                value: boat.speedLimit,
                min: 0.40,
                max: 1.00,
                divisions: 6,
                isDisabled: !liveControls,
                activeColor: p.safeGreen,
                onChanged: liveControls ? (val) => boat.setSpeedLimit(val) : null,
              ),
              const SizedBox(height: 8),

              // D1, D2 & T0.5: Motor Trim Balance
              Row(
                children: [
                  Expanded(
                    child: Text(
                      liveControls ? 'MOTOR TRIM' : 'MOTOR TRIM • $disabledReason',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    !liveControls
                        ? '—'
                        : (boat.trimBalance > 0
                            ? '+${(boat.trimBalance * 100).round()}% R'
                            : (boat.trimBalance < 0
                                ? '${(boat.trimBalance * 100).round()}% L'
                                : 'Center')),
                    style: p.telemetryValue.copyWith(
                      color: liveControls ? p.textPrimary : p.neutralGreyText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    height: 36,
                    isDisabled: !liveControls,
                    tooltip: liveControls ? 'Reset motor trim to center' : disabledReason,
                    onTap: liveControls ? () => boat.resetTrim() : null,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Text('Reset', style: p.pill.copyWith(color: p.infoBlueText)),
                  ),
                ],
              ),
              LiquidGlassSlider(
                value: boat.trimBalance,
                min: -0.20,
                max: 0.20,
                divisions: 20,
                isDisabled: !liveControls,
                activeColor: p.safeGreen,
                onChanged: liveControls ? (val) => boat.setTrimBalance(val) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 2: Cleaning & Deck Hardware (D1, D3, D4, D5)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'CONVEYOR • Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  LiquidGlassButton(
                    height: 36,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    tooltip: 'Adjust RivSweep collection width',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.straighten, size: 14, color: p.infoBlueText),
                        const SizedBox(width: 5),
                        Text('Width', style: p.pill.copyWith(color: p.infoBlueText)),
                      ],
                    ),
                  ),
                ],
              ),
              if (!liveControls) ...[
                const SizedBox(height: 4),
                Text(disabledReason, style: p.secondary.copyWith(color: p.neutralGreyText)),
              ],
              const SizedBox(height: 8),
              LiquidGlassSegmentedControl(
                selectedIndex: liveControls ? conveyorIdx : 1,
                items: const ['Reverse', 'Stop conveyor', 'Forward'],
                icons: const [Icons.fast_rewind_rounded, Icons.stop_circle_outlined, Icons.play_arrow_rounded],
                height: 44,
                isDisabled: !liveControls,
                activeColor: conveyorActiveColor,
                onSelect: (idx) {
                  if (!liveControls) return;
                  boat.sendConveyor(idx == 0 ? -1 : (idx == 1 ? 0 : 1));
                  _refreshLogs();
                },
              ),
              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('HEADLIGHTS', style: p.sectionLabel),
                  if (!liveControls)
                    Text('Unknown', style: p.secondary.copyWith(color: p.neutralGreyText)),
                ],
              ),
              const SizedBox(height: 6),
              // D4: When disconnected, show NO selection (-1)
              LiquidGlassSegmentedControl(
                selectedIndex: liveControls ? headlightIdx : -1,
                items: const ['Auto', 'On', 'Off'],
                icons: const [Icons.auto_awesome, Icons.lightbulb_rounded, Icons.lightbulb_outline],
                height: 40,
                isDisabled: !liveControls,
                activeColor: p.safeGreen,
                onSelect: (idx) {
                  if (!liveControls) return;
                  boat.setHeadlights(['AUTO', 'ON', 'OFF'][idx]);
                },
              ),
              const SizedBox(height: 8),

              LiquidGlassSwitchRow(
                leadingIcon: Icons.eco_outlined,
                title: 'Eco Mode',
                subtitle: liveControls
                    ? 'Low-rate telemetry to extend battery'
                    : disabledReason,
                value: boat.isEcoMode,
                isDisabled: !liveControls,
                activeColor: p.safeGreen,
                onChanged: liveControls ? (_) => boat.toggleEcoMode() : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 3: Station Keeping & Home (D5, D8, A5)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'STATION KEEPING',
                      style: p.sectionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!liveControls)
                    Text(
                      disabledReason,
                      style: p.secondary.copyWith(color: p.neutralGreyText),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // D8: Consistent "Anchor" / Hold-to-confirm "Release anchor"
              if (isAnchorActive)
                LiquidGlassHoldButton(
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  accentColor: p.warnAmber,
                  isDisabled: !liveControls,
                  tooltip: liveControls ? 'Hold 1.5s to release anchor' : disabledReason,
                  onConfirmed: liveControls
                      ? () {
                          boat.toggleAnchor();
                          _refreshLogs();
                        }
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.anchor, size: 18, color: p.warnAmberText),
                      const SizedBox(width: 8),
                      Text('Release anchor', style: p.button),
                    ],
                  ),
                )
              else
                LiquidGlassHoldButton(
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  accentColor: p.safeGreen,
                  isDisabled: !liveControls,
                  tooltip: liveControls ? 'Hold 1.5s to engage anchor hold' : disabledReason,
                  onConfirmed: liveControls
                      ? () {
                          boat.toggleAnchor();
                          _refreshLogs();
                        }
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.anchor_outlined, size: 18, color: p.textPrimary),
                      const SizedBox(width: 8),
                      Text('Anchor', style: p.button),
                    ],
                  ),
                ),

              const SizedBox(height: 12),
              // D8: Single merged "Set home" action with Boat position / Device GPS source choice + hold-to-confirm
              Text('Set home source', style: p.secondary),
              const SizedBox(height: 6),
              LiquidGlassSegmentedControl(
                selectedIndex: _homeSource == _HomeSource.boatGps ? 0 : 1,
                items: const ['Boat position', 'Device GPS'],
                icons: const [Icons.directions_boat_outlined, Icons.person_pin_circle_outlined],
                height: 40,
                isDisabled: !liveControls,
                activeColor: p.infoBlue,
                onSelect: (idx) {
                  setState(() {
                    _homeSource = idx == 0 ? _HomeSource.boatGps : _HomeSource.deviceGps;
                  });
                },
              ),
              const SizedBox(height: 8),
              LiquidGlassHoldButton(
                height: 48,
                borderRadius: BorderRadius.circular(12),
                accentColor: p.infoBlue,
                isDisabled: !liveControls,
                tooltip: liveControls
                    ? 'Hold 1.5s to set home from ${_homeSource == _HomeSource.boatGps ? "boat position" : "device GPS"}'
                    : disabledReason,
                onConfirmed: liveControls
                    ? () {
                        if (_homeSource == _HomeSource.boatGps) {
                          if (!boat.telemetry.hasValidGpsCoord) {
                            LiquidGlassToast.show(
                              context,
                              'Boat GPS fix required to set home at boat position.',
                              icon: Icons.gps_not_fixed_rounded,
                              accentColor: p.warnAmber,
                            );
                            return;
                          }
                          boat.setHome(LatLng(boat.telemetry.lat, boat.telemetry.lng));
                          _refreshLogs();
                          LiquidGlassToast.show(
                            context,
                            'Home set to RivSweep coordinates',
                            icon: Icons.home_work_rounded,
                            accentColor: p.safeGreen,
                          );
                        } else {
                          final op = DeviceLocationService.instance.currentCoord;
                          if (op != null) {
                            boat.setHome(op);
                            _refreshLogs();
                            LiquidGlassToast.show(
                              context,
                              'Home set to device GPS',
                              icon: Icons.person_pin_circle_rounded,
                              accentColor: p.safeGreen,
                            );
                          } else {
                            LiquidGlassToast.show(
                              context,
                              'Device GPS location unavailable',
                              icon: Icons.gps_not_fixed_rounded,
                              accentColor: p.warnAmber,
                            );
                          }
                        }
                      }
                    : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.home_work_outlined, size: 18, color: p.infoBlueText),
                    const SizedBox(width: 8),
                    Text('Set home', style: p.button),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPwmBar(RivSweepPalette p, String side, int? pwm) {
    final double norm = pwm == null ? 0.0 : (pwm.abs() / 255.0).clamp(0.0, 1.0);
    final Color barColor = pwm == null
        ? p.disabledTrack
        : (pwm >= 0 ? p.safeGreen : p.faultRed);

    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(side, style: p.secondary),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: LiquidGlassProgressBar(value: norm, height: 7, activeColor: barColor),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 44,
          child: Text(
            pwm == null ? '—' : '$pwm',
            textAlign: TextAlign.right,
            style: p.telemetryValue.copyWith(
              color: pwm == null ? p.neutralGreyText : p.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  // ====================================================================
  // TAB 1: MISSION (S1-S7, Fixed 4 Collapsible Sections: Setup, Safety, Zones, Overlays)
  // ====================================================================
  Widget _buildMissionTab(BoatProvider boat, MissionProvider mission, RivSweepPalette p) {
    final bool isTapActive = mission.interactionMode == MapInteractionMode.tapToNavigate;
    final bool isGridDrawing = mission.interactionMode == MapInteractionMode.drawGridPolygon;
    final bool isGeofenceDrawing = mission.interactionMode == MapInteractionMode.drawGeofencePolygon;
    final bool canLaunch = mission.canLaunchSweep(boat);
    final String? routeTestReason = boat.routeTestDisabledReason;
    final String disabledReason = boat.controlDisabledReason ?? 'Not connected';

    // S1 Return-home status badge state
    final int routePts = mission.computedReverseRoute.length;
    final RivSemanticTone rthTone;
    final String rthLabel;
    if (!boat.hasLiveFeed) {
      rthTone = RivSemanticTone.neutralGrey;
      rthLabel = 'Connect to check';
    } else if (routePts == 0) {
      rthTone = RivSemanticTone.warnAmber;
      rthLabel = 'Not ready: no route points';
    } else {
      rthTone = RivSemanticTone.safeGreen;
      rthLabel = 'Return home ready · $routePts pts';
    }

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        10,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // 1. Collapsible SETUP Section (S2, S3, S5)
        _collapsibleSection(
          p: p,
          title: 'SETUP',
          subtitle: !boat.hasLiveFeed ? 'Configure before connecting' : null,
          icon: Icons.tune_rounded,
          expanded: _setupExpanded,
          onToggle: () => setState(() => _setupExpanded = !_setupExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // S5: Disable Tap-to-Navigate toggle itself with explicit reason
              LiquidGlassSwitchRow(
                leadingIcon: Icons.touch_app_outlined,
                title: 'Tap-to-Navigate',
                subtitle: boat.areDriveControlsEnabled
                    ? 'Tap the river map to set a target'
                    : disabledReason,
                value: boat.areDriveControlsEnabled && isTapActive,
                isDisabled: !boat.areDriveControlsEnabled,
                activeColor: p.safeGreen,
                onChanged: boat.areDriveControlsEnabled
                    ? (val) => mission.setInteractionMode(
                          val ? MapInteractionMode.tapToNavigate : MapInteractionMode.none,
                        )
                    : null,
              ),
              if (mission.tapWaypoint != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.neutralGreyFill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.location_on, size: 16, color: p.infoBlueText),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Target: ${mission.tapWaypoint!.latitude.toStringAsFixed(5)}, ${mission.tapWaypoint!.longitude.toStringAsFixed(5)}',
                          style: p.technical.copyWith(color: p.infoBlueText),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                LiquidGlassButton(
                  width: double.infinity,
                  height: 44,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: p.faultRed,
                  backgroundColor: p.faultRedFill,
                  onTap: () => mission.clearTapWaypoint(),
                  child: Text('Cancel waypoint', style: p.button.copyWith(color: p.faultRedText)),
                ),
              ],
              const SizedBox(height: 12),

              // S2: Swath width row with tappable field + separate Pattern selector
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text('Swath width', style: p.body.copyWith(fontWeight: FontWeight.w500)),
                  ),
                  LiquidGlassButton(
                    height: 36,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    borderColor: p.infoBlue.withOpacity(0.6),
                    tooltip: 'Set RivSweep collection swath width',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                          style: p.pill.copyWith(color: p.infoBlueText),
                        ),
                        const SizedBox(width: 5),
                        Icon(Icons.edit, size: 13, color: p.infoBlueText),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('Pattern', style: p.secondary),
              const SizedBox(height: 6),
              LiquidGlassSegmentedControl(
                selectedIndex: mission.coveragePattern == CoveragePatternMode.boustrophedon ? 0 : 1,
                items: const ['Serpentine', 'Perimeter'],
                icons: const [Icons.view_stream_rounded, Icons.crop_square_rounded],
                height: 40,
                activeColor: p.infoBlue,
                onSelect: (idx) {
                  mission.setCoveragePattern(
                    idx == 0 ? CoveragePatternMode.boustrophedon : CoveragePatternMode.perimeter,
                  );
                },
              ),

              if (mission.lawnmowerWaypoints.isNotEmpty) ...[
                const SizedBox(height: 12),
                LiquidGlassProgressBar(
                  value: (mission.currentWaypointIndex / mission.lawnmowerWaypoints.length).clamp(0.0, 1.0),
                  height: 7,
                  activeColor: p.safeGreen,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'WP ${mission.currentWaypointIndex + 1} / ${mission.lawnmowerWaypoints.length}',
                      style: p.telemetryValue,
                    ),
                    Text(
                      mission.missionStatus == MissionStatus.running
                          ? 'Running'
                          : (mission.missionStatus == MissionStatus.paused ? 'Paused' : 'Ready'),
                      style: p.pill.copyWith(
                        color: mission.missionStatus == MissionStatus.running
                            ? p.safeGreenText
                            : p.warnAmberText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (mission.missionStatus == MissionStatus.idle || mission.missionStatus == MissionStatus.completed) ...[
                  LiquidGlassButton(
                    width: double.infinity,
                    height: 48,
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: p.safeGreenFill,
                    borderColor: p.safeGreen,
                    isDisabled: !canLaunch,
                    tooltip: canLaunch ? 'Start coverage mission' : boat.preLaunchSummaryText,
                    onTap: canLaunch
                        ? () {
                            HapticFeedback.mediumImpact();
                            mission.startMission(boat);
                            _refreshLogs();
                          }
                        : null,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.play_arrow_rounded,
                          color: canLaunch ? p.safeGreenText : p.neutralGreyText,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Start coverage',
                            style: p.button,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!canLaunch) ...[
                    const SizedBox(height: 4),
                    Text(
                      !boat.hasLiveFeed ? 'Connect to check readiness' : boat.preLaunchSummaryText,
                      style: p.secondary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          height: 48,
                          borderRadius: BorderRadius.circular(12),
                          borderColor: mission.missionStatus == MissionStatus.running
                              ? p.warnAmber
                              : p.safeGreen,
                          onTap: () {
                            if (mission.missionStatus == MissionStatus.running) {
                              mission.pauseMission(boat);
                            } else {
                              mission.resumeMission(boat);
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                mission.missionStatus == MissionStatus.running
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                                color: mission.missionStatus == MissionStatus.running
                                    ? p.warnAmberText
                                    : p.safeGreenText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                mission.missionStatus == MissionStatus.running ? 'Pause' : 'Resume',
                                style: p.button,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LiquidGlassButton(
                        width: 96,
                        height: 48,
                        borderRadius: BorderRadius.circular(12),
                        backgroundColor: p.faultRedFill,
                        borderColor: p.faultRed,
                        onTap: () => mission.cancelMission(boat),
                        child: Text('Abort', style: p.button.copyWith(color: p.faultRedText)),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Collapsible SAFETY Section (S1, S7)
        _collapsibleSection(
          p: p,
          title: 'SAFETY',
          icon: Icons.security_rounded,
          expanded: _safetyExpanded,
          onToggle: () => setState(() => _safetyExpanded = !_safetyExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                message: 'Guards boundary using polygon check and auto return-home',
                child: LiquidGlassSwitchRow(
                  leadingIcon: Icons.security_rounded,
                  title: 'Virtual Geofence',
                  subtitle: 'Auto return-home boundary guard',
                  value: mission.geofenceArmed,
                  activeColor: p.safeGreen,
                  onChanged: (val) => mission.toggleGeofenceArmed(val),
                ),
              ),
              const SizedBox(height: 8),
              // S1 Return-home readiness indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: p.fillFor(rthTone),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.accentFor(rthTone).withOpacity(0.55)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.sync_rounded, size: 16, color: p.onFillTextFor(rthTone)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        rthLabel,
                        style: p.secondary.copyWith(color: p.onFillTextFor(rthTone)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    LiquidGlassOrb(
                      size: 36,
                      isDisabled: !boat.hasLiveFeed,
                      tooltip: boat.hasLiveFeed
                          ? 'Sync return-home route to RivSweep'
                          : 'Connect to sync return-home route',
                      onTap: boat.hasLiveFeed
                          ? () {
                              mission.forceSyncRthRoute(boat);
                              LiquidGlassToast.show(context, 'Return-home route synced');
                            }
                          : null,
                      child: Icon(
                        Icons.cloud_upload_outlined,
                        size: 16,
                        color: boat.hasLiveFeed ? p.infoBlueText : p.neutralGreyText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // S7: Simulation tool card gated when not connected and disarmed
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.neutralGreyFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.rimLightEdge),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SIMULATION TOOL • Connected & Disarmed Only',
                      style: p.sectionLabel,
                    ),
                    const SizedBox(height: 8),
                    LiquidGlassButton(
                      width: double.infinity,
                      height: 44,
                      borderRadius: BorderRadius.circular(10),
                      borderColor: routeTestReason == null ? p.warnAmber : p.rimLightEdge,
                      isDisabled: routeTestReason != null,
                      tooltip: routeTestReason ?? 'Test Return-home route while disarmed',
                      onTap: routeTestReason == null ? () => RthRouteTestPage.open(context) : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.alt_route_rounded,
                            size: 18,
                            color: routeTestReason == null ? p.warnAmberText : p.neutralGreyText,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              routeTestReason == null
                                  ? 'Test RTH route'
                                  : 'Test RTH route • $routeTestReason',
                              overflow: TextOverflow.ellipsis,
                              style: p.button,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Collapsible ZONES Section
        _collapsibleSection(
          p: p,
          title: 'ZONES',
          icon: Icons.polyline_rounded,
          expanded: _zonesExpanded,
          onToggle: () => setState(() => _zonesExpanded = !_zonesExpanded),
          child: Column(
            children: [
              LiquidGlassButton(
                width: double.infinity,
                height: 44,
                borderRadius: BorderRadius.circular(12),
                borderColor: p.infoBlue,
                isSelected: isGridDrawing,
                activeColor: p.infoBlue,
                tooltip: 'Tap map corners to define sweep zone',
                onTap: () => mission.setInteractionMode(
                  isGridDrawing ? MapInteractionMode.none : MapInteractionMode.drawGridPolygon,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.draw, size: 17, color: p.infoBlueText),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isGridDrawing ? 'Drawing active (tap map)' : 'Draw coverage zone',
                        style: p.button,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: p.rimLightEdge,
                      isSelected: isGeofenceDrawing,
                      activeColor: p.infoBlue,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tooltip: 'Tap map corners to draw geofence polygon',
                      onTap: () => mission.setInteractionMode(
                        isGeofenceDrawing ? MapInteractionMode.none : MapInteractionMode.drawGeofencePolygon,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit_road, size: 16, color: p.textPrimary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isGeofenceDrawing ? 'Drawing...' : 'Draw geofence',
                              overflow: TextOverflow.ellipsis,
                              style: p.pill,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LiquidGlassButton(
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      borderColor: p.rimLightEdge,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tooltip: 'Detect river boundaries around RivSweep',
                      onTap: () async {
                        final detected = await mission.detectRiverAroundBoat(boat);
                        if (context.mounted) {
                          LiquidGlassToast.show(
                            context,
                            detected
                                ? 'River boundaries detected and return-home synced'
                                : 'Synced return-home route along river corridor',
                            icon: Icons.water_rounded,
                            accentColor: p.infoBlue,
                          );
                        }
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.water, size: 16, color: p.infoBlueText),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Detect river',
                              overflow: TextOverflow.ellipsis,
                              style: p.pill,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. Collapsible OVERLAYS Section (S4 removed Always-Show-Compass here; S6 matches map track colors)
        _collapsibleSection(
          p: p,
          title: 'OVERLAYS',
          icon: Icons.layers_outlined,
          expanded: _overlaysExpanded,
          onToggle: () => setState(() => _overlaysExpanded = !_overlaysExpanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiquidGlassSwitchRow(
                title: 'Water Quality Heatmap',
                subtitle: 'Turbidity index gradient overlay',
                value: mission.showHeatmap,
                activeColor: p.safeGreen,
                onChanged: (v) => mission.toggleHeatmap(v),
              ),
              LiquidGlassSwitchRow(
                title: 'River Flow Vectors',
                subtitle: 'Current drift direction arrows',
                value: mission.showFlowVectors,
                activeColor: p.safeGreen,
                onChanged: (v) => mission.toggleFlowVectors(v),
              ),
              LiquidGlassSwitchRow(
                title: 'Point of No Return (PNR) Ring',
                subtitle: boat.hasLiveFeed
                    ? 'Home ${boat.distanceToHomeMeters.toStringAsFixed(0)} m • Safe ${(boat.telemetry.estimatedRangeMeters / 2.0).toStringAsFixed(0)} m'
                    : 'Last known safe range ring',
                value: mission.showPnrRing,
                activeColor: p.safeGreen,
                onChanged: (v) => mission.togglePnrRing(v),
              ),
              const SizedBox(height: 8),
              // S6: Legend matches map path colors directly
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: p.neutralGreyFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.rimLightEdge),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 14,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.mapCleanedTrack,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Cleaned',
                        style: p.secondary.copyWith(color: p.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      width: 14,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.mapRemainingTrack,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Remaining',
                        style: p.secondary.copyWith(color: p.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _collapsibleSection({
    required RivSweepPalette p,
    required String title,
    String? subtitle,
    required IconData icon,
    required bool expanded,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Row(
              children: [
                Icon(icon, size: 17, color: p.infoBlueText),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: p.sectionLabel),
                      if (subtitle != null)
                        Text(subtitle, style: p.secondary, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                Icon(
                  expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 20,
                  color: p.textSecondary,
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            child,
          ],
        ],
      ),
    );
  }

  // ====================================================================
  // TAB 2: LOGS & DATA (L1-L7, P2)
  // ====================================================================
  Widget _buildLogsTab(BoatProvider boat, MissionProvider mission, RivSweepPalette p) {
    final telemetry = boat.telemetry;
    final bool hasLive = boat.hasLiveFeed;
    final headingSol = boat.evaluateHeadingForBearing(0.0);
    final failingChecks = boat.failingPreLaunchChecks;
    final bool canLaunch = hasLive && failingChecks.isEmpty;

    // L2: Single readiness summary line matching connection & check states
    final RivSemanticTone readinessTone = !hasLive
        ? RivSemanticTone.neutralGrey
        : (failingChecks.isEmpty ? RivSemanticTone.safeGreen : RivSemanticTone.warnAmber);
    final String readinessLine = !hasLive
        ? 'Connect to check readiness'
        : (failingChecks.isEmpty
            ? 'Ready to launch'
            : '${failingChecks.length} ${failingChecks.length == 1 ? 'check' : 'checks'} failing: ${failingChecks.join(', ')}');

    // L6: Deduplicate E_STOP ONLY if exact same timestamp; keep genuine repeated presses
    final List<Map<String, String>> visibleLogs = [];
    for (final entry in _actionLogs) {
      if (visibleLogs.isNotEmpty &&
          entry['action'] == 'E_STOP' &&
          visibleLogs.last['action'] == 'E_STOP' &&
          entry['timestamp'] == visibleLogs.last['timestamp']) {
        continue;
      }
      visibleLogs.add(entry);
    }

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 12,
        10,
        widget.compact ? 10 : 12,
        24,
      ),
      children: [
        // GROUP 1: Pre-Launch Boat Readiness (L1-L4: NO Up to date badge here)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PRE-LAUNCH READINESS', style: p.sectionLabel),
              const SizedBox(height: 6),
              Text(
                readinessLine,
                style: p.body.copyWith(
                  color: p.onFillTextFor(readinessTone),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 10),
              // L4: Unknown readiness tiles show "—" with "No data" in neutral grey (never amber/red)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _readinessTile(
                    p: p,
                    title: 'GPS',
                    status: !hasLive ? '—' : (telemetry.gpsFix ? 'Fix OK' : 'No fix'),
                    subtitle: !hasLive ? 'No data' : null,
                    tone: !hasLive
                        ? RivSemanticTone.neutralGrey
                        : (telemetry.gpsFix ? RivSemanticTone.safeGreen : RivSemanticTone.warnAmber),
                  ),
                  _readinessTile(
                    p: p,
                    title: 'IMU',
                    status: !hasLive ? '—' : (telemetry.imuOk ? 'OK' : 'Offline'),
                    subtitle: !hasLive ? 'No data' : null,
                    tone: !hasLive
                        ? RivSemanticTone.neutralGrey
                        : (telemetry.imuOk ? RivSemanticTone.safeGreen : RivSemanticTone.warnAmber),
                  ),
                  _readinessTile(
                    p: p,
                    title: 'Battery',
                    status: !hasLive
                        ? '—'
                        : (telemetry.battOk ? '${telemetry.batteryPct.toStringAsFixed(0)}%' : 'No sensor'),
                    subtitle: !hasLive ? 'No data' : null,
                    tone: !hasLive
                        ? RivSemanticTone.neutralGrey
                        : (telemetry.battOk && telemetry.batteryPct > 25
                            ? RivSemanticTone.safeGreen
                            : RivSemanticTone.warnAmber),
                  ),
                  _readinessTile(
                    p: p,
                    title: 'Motor temp',
                    status: !hasLive
                        ? '—'
                        : (telemetry.tempOk ? '${telemetry.driverTemp.toStringAsFixed(0)}°C' : 'No sensor'),
                    subtitle: !hasLive ? 'No data' : null,
                    tone: !hasLive
                        ? RivSemanticTone.neutralGrey
                        : (!telemetry.tempOk
                            ? RivSemanticTone.neutralGrey
                            : (telemetry.driverTemp > 70
                                ? RivSemanticTone.faultRed
                                : (telemetry.driverTemp > 55
                                    ? RivSemanticTone.warnAmber
                                    : RivSemanticTone.safeGreen))),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // L3: Launch gate tied strictly to green readiness + live link
              LiquidGlassButton(
                width: double.infinity,
                height: 44,
                borderRadius: BorderRadius.circular(12),
                backgroundColor: p.safeGreenFill,
                borderColor: p.safeGreen,
                isDisabled: !canLaunch,
                tooltip: canLaunch ? 'Ready to launch sweep mission' : readinessLine,
                onTap: canLaunch
                    ? () {
                        widget.onTabChanged(1);
                      }
                    : null,
                child: Text(
                  canLaunch ? 'Launch coverage mission' : 'Launch blocked',
                  style: p.button,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!canLaunch) ...[
                const SizedBox(height: 5),
                Text(
                  readinessLine,
                  style: p.secondary,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 2: Live Telemetry Table (L5, B2, D9)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text('LIVE TELEMETRY', style: p.sectionLabel, overflow: TextOverflow.ellipsis),
                  ),
                  LiquidGlassButton(
                    height: 32,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tooltip: 'Adjust RivSweep swath width',
                    onTap: () => _showBoatWidthDialog(context, mission),
                    child: Text(
                      'Width ${mission.boatWidthMeters.toStringAsFixed(2)} m',
                      style: p.pill.copyWith(color: p.infoBlueText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _metricRow(p, 'RivSweep unit', boat.boatName),
              _metricRow(
                p,
                'GPS fix',
                hasLive
                    ? (!telemetry.gpsOk ? 'No sensor' : (telemetry.gpsFix ? '3D lock' : 'No fix'))
                    : '—',
                isMissing: !hasLive || !telemetry.gpsOk,
              ),
              _metricRow(
                p,
                'Coordinates',
                hasLive && telemetry.hasValidGpsCoord
                    ? '${telemetry.lat.toStringAsFixed(5)}, ${telemetry.lng.toStringAsFixed(5)}'
                    : '—',
                isMissing: !hasLive || !telemetry.hasValidGpsCoord,
              ),
              _metricRow(
                p,
                'Distance home',
                hasLive && telemetry.hasValidGpsCoord
                    ? '${boat.distanceToHomeMeters.toStringAsFixed(1)} m'
                    : '—',
                isMissing: !hasLive || !telemetry.hasValidGpsCoord,
              ),
              _metricRow(
                p,
                'Heading',
                hasLive
                    ? (headingSol.isAvailable ? '${headingSol.cardinalText} (${headingSol.activeSource})' : '—')
                    : '—',
                isMissing: !hasLive || !headingSol.isAvailable,
              ),
              _metricRow(
                p,
                'Speed',
                hasLive && telemetry.gpsOk ? '${telemetry.speed.toStringAsFixed(2)} m/s' : '—',
                isMissing: !hasLive || !telemetry.gpsOk,
              ),
              _metricRow(
                p,
                'Turbidity',
                hasLive && telemetry.turbOk ? '${telemetry.turbidity.toStringAsFixed(1)} NTU' : '—',
                isMissing: !hasLive || !telemetry.turbOk,
              ),
              _metricRow(
                p,
                'Battery',
                hasLive && telemetry.battOk
                    ? '${telemetry.batteryV.toStringAsFixed(2)}V (${telemetry.batteryPct.toStringAsFixed(0)}%)'
                    : '—',
                isMissing: !hasLive || !telemetry.battOk,
              ),
              Tooltip(
                message: 'BTS7960 dual H-bridge motor driver temperature sensor',
                child: _metricRow(
                  p,
                  'Motor driver temp',
                  hasLive && telemetry.tempOk ? '${telemetry.driverTemp.toStringAsFixed(1)}°C' : '—',
                  isMissing: !hasLive || !telemetry.tempOk,
                ),
              ),
              _metricRow(
                p,
                'Return home sync',
                hasLive ? '#${telemetry.rthSeq} • ${telemetry.rthStage}' : '—',
                isMissing: !hasLive,
              ),
              _metricRow(
                p,
                'Latency',
                hasLive ? '${boat.latencyMs} ms' : '—',
                isMissing: !hasLive,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // GROUP 3: Mission Log & Field Guide (L6, A5, P2)
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          padding: const EdgeInsets.all(12),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Tooltip(
                      message: 'Stored locally in SQLite telemetry and action vault',
                      child: Text('MISSION LOG', style: p.sectionLabel, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  // L6: Neutral text colour, always matches visible entries count
                  Text(
                    '${visibleLogs.length} ${visibleLogs.length == 1 ? 'entry' : 'entries'}',
                    style: p.secondary.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (visibleLogs.isEmpty)
                Text('No mission log entries yet.', style: p.secondary)
              else
                ...visibleLogs.take(8).map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _formatLogTime(entry['timestamp'] ?? ''),
                            style: p.logTime.copyWith(color: p.textSecondary),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _humanizeLogEntry(
                                entry['action'] ?? '',
                                entry['details'] ?? '',
                              ),
                              style: p.logMessage,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                    )),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassButton(
                      height: 46,
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: p.infoBlueFill,
                      borderColor: p.infoBlue,
                      onTap: () async {
                        try {
                          final path = await DatabaseService.instance.exportCsv();
                          if (context.mounted) {
                            LiquidGlassToast.show(
                              context,
                              'CSV saved to $path',
                              icon: Icons.download_done_rounded,
                              accentColor: p.safeGreen,
                            );
                          }
                          _refreshLogs();
                        } catch (e) {
                          if (context.mounted) {
                            LiquidGlassToast.show(
                              context,
                              'Export failed: $e',
                              icon: Icons.error_outline,
                              accentColor: p.faultRed,
                            );
                          }
                        }
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.download_rounded, size: 17, color: p.infoBlueText),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text('Export CSV', overflow: TextOverflow.ellipsis, style: p.button),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: p.faultRedFill,
                    borderColor: p.faultRed,
                    onTap: () async {
                      final confirm = await showLiquidGlassDialog<bool>(
                        context: context,
                        maxWidth: 400,
                        accentColor: p.faultRed,
                        builder: (ctx) {
                          final dp = RivSweepTheme.of(ctx);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Clear mission log?', style: dp.titleScreen),
                              const SizedBox(height: 8),
                              Text(
                                'This removes all recorded telemetry, drift vectors, and operator audit logs.',
                                style: dp.body,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  LiquidGlassButton(
                                    height: 42,
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => Navigator.pop(ctx, false),
                                    child: Text('Cancel', style: dp.button),
                                  ),
                                  const SizedBox(width: 8),
                                  LiquidGlassButton(
                                    height: 42,
                                    borderRadius: BorderRadius.circular(10),
                                    backgroundColor: dp.faultRedFill,
                                    borderColor: dp.faultRed,
                                    onTap: () => Navigator.pop(ctx, true),
                                    child: Text(
                                      'Clear logs',
                                      style: dp.button.copyWith(color: dp.faultRedText),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      );
                      if (confirm == true) {
                        await DatabaseService.instance.clearAllLogs();
                        await DatabaseService.instance.logOperatorAction('CLEAR_LOGS', 'Mission log cleared');
                        _refreshLogs();
                      }
                    },
                    child: Text('Clear', style: p.button.copyWith(color: p.faultRedText)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiquidGlassButton(
                width: double.infinity,
                height: 46,
                borderRadius: BorderRadius.circular(12),
                borderColor: p.rimLightEdge,
                onTap: () => OperatorGuidePage.open(context),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 17, color: p.infoBlueText),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Operator field guide',
                        overflow: TextOverflow.ellipsis,
                        style: p.button,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _formatLogTime(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return '--:--:--';
    final h = parsed.hour.toString().padLeft(2, '0');
    final m = parsed.minute.toString().padLeft(2, '0');
    final s = parsed.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  /// L6: Translate internal codes into plain operator sentences
  static String _humanizeLogEntry(String code, String details) {
    switch (code) {
      case 'DEMO_OFF':
        return 'Demo mode off';
      case 'DEMO_ON':
        return 'Demo mode on';
      case 'E_STOP':
        return 'Emergency stop triggered';
      case 'CLEAR_LOGS':
        return 'Mission log cleared';
      case 'ARM':
        return 'Motors armed';
      case 'DISARM':
        return details.isNotEmpty ? 'Motors disarmed ($details)' : 'Motors disarmed';
      case 'RTH':
        return 'Return home started';
      case 'CANCEL_RTH':
        return 'Return home cancelled';
      case 'ANCHOR':
        return 'Anchor hold engaged';
      case 'RELEASE_ANCHOR':
        return 'Anchor released';
      case 'SET_HOME':
        return details.isNotEmpty ? details : 'Home dock updated';
      case 'USB_CONNECT':
        return details.isNotEmpty ? details : 'Connected via USB';
      default:
        return details.isNotEmpty ? details : code;
    }
  }

  Widget _buildFirmwareLauncherTab() {
    return EspFirmwareCenterPanel(
      inline: true,
      onClose: () => widget.onTabChanged(0),
      scrollController: widget.scrollController,
    );
  }

  Widget _readinessTile({
    required RivSweepPalette p,
    required String title,
    required String status,
    String? subtitle,
    required RivSemanticTone tone,
  }) {
    final border = p.accentFor(tone);
    final fill = p.fillFor(tone);
    final fg = p.onFillTextFor(tone);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border.withOpacity(0.75), width: 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: p.headerLabel),
          const SizedBox(height: 3),
          Text(
            status,
            style: p.pill.copyWith(
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: p.secondary.copyWith(color: fg)),
          ],
        ],
      ),
    );
  }

  Widget _metricRow(RivSweepPalette p, String label, String value, {bool isMissing = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: p.secondary, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: p.telemetryValue.copyWith(
                color: isMissing ? p.neutralGreyText : p.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  void _showBoatWidthDialog(BuildContext context, MissionProvider mission) {
    final controller = TextEditingController(text: mission.boatWidthMeters.toStringAsFixed(2));
    showLiquidGlassDialog<void>(
      context: context,
      maxWidth: 430,
      accentColor: RivSweepTheme.of(context).infoBlue,
      builder: (ctx) {
        final p = RivSweepTheme.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.straighten_rounded, color: p.infoBlueText, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Swath width',
                    style: p.titleScreen,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Enter RivSweep collection width in meters. Coverage pass spacing updates automatically.',
              style: p.body,
            ),
            const SizedBox(height: 14),
            LiquidGlassInput(
              controller: controller,
              label: 'Swath width (m)',
              technical: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              suffixText: 'm',
            ),
            const SizedBox(height: 12),
            Text('QUICK PRESETS', style: p.sectionLabel),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [0.50, 0.85, 1.00, 1.20, 1.50, 2.00].map((preset) {
                final isSelected = (mission.boatWidthMeters - preset).abs() < 0.01;
                return LiquidGlassButton(
                  height: 36,
                  borderRadius: BorderRadius.circular(10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  isSelected: isSelected,
                  activeColor: p.infoBlue,
                  onTap: () => controller.text = preset.toStringAsFixed(2),
                  child: Text(
                    '${preset.toStringAsFixed(2)} m',
                    style: p.pill.copyWith(color: isSelected ? p.infoBlueText : p.textPrimary),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                LiquidGlassButton(
                  height: 42,
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(ctx).pop(),
                  child: Text('Cancel', style: p.button),
                ),
                const SizedBox(width: 8),
                LiquidGlassButton(
                  height: 42,
                  borderRadius: BorderRadius.circular(10),
                  backgroundColor: p.infoBlueFill,
                  borderColor: p.infoBlue,
                  onTap: () {
                    final val = double.tryParse(controller.text);
                    if (val != null && val >= 0.2 && val <= 10.0) {
                      mission.setBoatWidthMeters(val);
                      Navigator.of(ctx).pop();
                      LiquidGlassToast.show(
                        context,
                        'Swath width updated to ${val.toStringAsFixed(2)} m',
                        icon: Icons.straighten_rounded,
                        accentColor: p.infoBlue,
                      );
                    }
                  },
                  child: Text('Apply', style: p.button.copyWith(color: p.infoBlueText)),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DriveCompassDialPainter extends CustomPainter {
  final double headingDeg;
  final Color needleColor;
  final Color northTickColor;
  final Color ringColor;
  final bool isLive;

  const _DriveCompassDialPainter({
    required this.headingDeg,
    required this.needleColor,
    required this.northTickColor,
    required this.ringColor,
    required this.isLive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy - radius + 4),
      Paint()
        ..color = northTickColor
        ..strokeWidth = 1.6,
    );

    if (isLive) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(headingDeg * 3.1415926535 / 180.0);

      final path = Path()
        ..moveTo(0, -(radius - 4))
        ..lineTo(4.5, 4)
        ..lineTo(0, 1.5)
        ..lineTo(-4.5, 4)
        ..close();

      canvas.drawPath(path, Paint()..color = needleColor);
      canvas.restore();
    } else {
      canvas.drawCircle(center, 3, Paint()..color = needleColor.withOpacity(0.55));
    }
  }

  @override
  bool shouldRepaint(_DriveCompassDialPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg ||
      oldDelegate.needleColor != needleColor ||
      oldDelegate.northTickColor != northTickColor ||
      oldDelegate.ringColor != ringColor ||
      oldDelegate.isLive != isLive;
}
