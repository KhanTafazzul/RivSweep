import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/glass_control_dock.dart';
import '../widgets/hud_pills.dart';
import '../widgets/joystick_pad.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/map_view.dart';

class TabletLayout extends StatefulWidget {
  const TabletLayout({super.key});

  @override
  State<TabletLayout> createState() => _TabletLayoutState();
}

class _TabletLayoutState extends State<TabletLayout> {
  int _selectedTab = 0;
  bool _isInspectorOpen = true;

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final p = RivSweepTheme.of(context);
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: p.canvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Bleed Map Canvas
          Positioned.fill(
            child: RiverMapView(
              leftClusterInset: 108.0,
              rightClusterInset: _isInspectorOpen ? 356.0 : 16.0,
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Safety Alert Banner
          HudSafetyAlertBanner(
            top: topInset + 92,
            left: 96,
            right: _isInspectorOpen ? 360 : 12,
          ),

          // 3. Top Floating Header (H1-H7, 48dp touch targets)
          Positioned(
            top: topInset + RivSweepTheme.space12,
            left: RivSweepTheme.space12,
            right: RivSweepTheme.space12,
            height: 68,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              alignment: Alignment.center,
              borderRadius: RivSweepTheme.borderPanel,
              padding: const EdgeInsets.symmetric(
                horizontal: RivSweepTheme.space12,
                vertical: RivSweepTheme.space8,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 960;
                  return Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const HudBrandCluster(compact: true),
                              const SizedBox(width: RivSweepTheme.space8),
                              const HudConnectionPill(compact: true),
                              const SizedBox(width: RivSweepTheme.space8),
                              HudTelemetryRow(compact: isCompact),
                              const SizedBox(width: RivSweepTheme.space8),
                              const HudMaxLimitPill(compact: true),
                              const HudAppUpdatePill(compact: true),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: RivSweepTheme.space8),
                      DynamicRthPill(
                        isRthActive: boat.telemetry.mode == 'RTH',
                        isDisabled: !boat.areDriveControlsEnabled,
                        disabledReason: boat.controlDisabledReason,
                        onTap: () => boat.toggleRth(),
                        compact: true,
                      ),
                      const SizedBox(width: RivSweepTheme.space8),
                      DynamicStopStartPill(
                        isStopped: boat.telemetry.mode == 'STOP',
                        isPaused: mission.missionStatus == MissionStatus.paused,
                        onTap: () {
                          mission.pauseMission(boat);
                          boat.emergencyStop();
                        },
                        compact: true,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          // 4. Floating Left Navigation Rail (4 Domains: DRIVE | MISSION | LOGS | FIRMWARE)
          Positioned(
            left: RivSweepTheme.space12,
            top: topInset + 92,
            bottom: RivSweepTheme.space16,
            width: 84,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: RivSweepTheme.borderPanel,
              padding: const EdgeInsets.symmetric(vertical: RivSweepTheme.space12),
              child: Column(
                children: [
                  _navRailItem(0, Icons.gamepad_outlined, 'Drive'),
                  const SizedBox(height: RivSweepTheme.space8),
                  _navRailItem(1, Icons.alt_route_rounded, 'Mission'),
                  const SizedBox(height: RivSweepTheme.space8),
                  _navRailItem(2, Icons.analytics_outlined, 'Logs'),
                  const SizedBox(height: RivSweepTheme.space8),
                  _navRailItem(3, Icons.memory_rounded, 'Firmware'),
                  const Spacer(),
                  LiquidGlassOrb(
                    size: RivSweepTheme.minTouchTarget,
                    accentColor: p.infoBlue,
                    semanticLabel: _isInspectorOpen ? 'Collapse inspector' : 'Expand inspector',
                    tooltip: _isInspectorOpen ? 'Collapse inspector' : 'Expand inspector',
                    onTap: () => setState(() => _isInspectorOpen = !_isInspectorOpen),
                    child: Icon(
                      _isInspectorOpen ? Icons.last_page : Icons.first_page,
                      color: p.infoBlue,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 5. Collapsible Floating Right Glass Inspector (Width 344px)
          AnimatedPositioned(
            duration: RivSweepTheme.regularDuration,
            curve: RivSweepTheme.easeOut,
            top: topInset + 92,
            bottom: RivSweepTheme.space16,
            right: _isInspectorOpen ? RivSweepTheme.space12 : -360,
            width: 344,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: LiquidGlassTheme.radiusOuterPanel,
              child: GlassControlDock(
                selectedTab: _selectedTab,
                onTabChanged: (idx) => setState(() => _selectedTab = idx),
                onCloseInspector: () => setState(() => _isInspectorOpen = false),
                showSegmentedHeader: true,
                compact: true,
              ),
            ),
          ),

          // 6. Two-Handed Tablet Thumb Orbs (When DRIVE active & Inspector collapsed)
          if (_selectedTab == 0 && !_isInspectorOpen) ...[
            Positioned(
              left: 98,
              bottom: 24,
              child: LiquidGlassJoystick(
                size: 156,
                isDisabled: !boat.areDriveControlsEnabled || !boat.isArmed,
                disabledReason: !boat.areDriveControlsEnabled
                    ? (boat.controlDisabledReason ?? 'Not connected')
                    : 'Tap ARMED to drive',
                onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
              ),
            ),
            Positioned(
              right: 16,
              bottom: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  LiquidGlassButton(
                    borderRadius: RivSweepTheme.borderCard,
                    activeColor: p.safeGreen,
                    isSelected: boat.areDriveControlsEnabled && boat.telemetry.conveyor != 0,
                    isDisabled: !boat.areDriveControlsEnabled,
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Cycle conveyor (Forward / Stop conveyor / Reverse)'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    onTap: boat.areDriveControlsEnabled ? () => boat.cycleConveyor() : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cleaning_services_outlined,
                          size: 16,
                          color: boat.areDriveControlsEnabled && boat.telemetry.conveyor != 0
                              ? p.safeGreen
                              : p.neutralGrey,
                        ),
                        const SizedBox(width: RivSweepTheme.space8),
                        Text(
                          boat.telemetry.conveyor == 1
                              ? 'Conveyor: Fwd'
                              : (boat.telemetry.conveyor == -1 ? 'Conveyor: Rev' : 'Stop conveyor'),
                          style: p.button.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: RivSweepTheme.space8),
                  if (boat.telemetry.mode == 'ANCHOR')
                    LiquidGlassHoldButton(
                      borderRadius: RivSweepTheme.borderCard,
                      accentColor: p.warnAmber,
                      isDisabled: !boat.areDriveControlsEnabled,
                      tooltip: boat.areDriveControlsEnabled
                          ? 'Hold 1.5s to release anchor'
                          : (boat.controlDisabledReason ?? 'Not connected'),
                      onConfirmed: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.anchor, size: 16, color: p.warnAmber),
                          const SizedBox(width: RivSweepTheme.space8),
                          Text('Release anchor', style: p.button.copyWith(fontSize: 13)),
                        ],
                      ),
                    )
                  else
                    LiquidGlassButton(
                      onTap: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                      isDisabled: !boat.areDriveControlsEnabled,
                      borderRadius: RivSweepTheme.borderCard,
                      activeColor: p.warnAmber,
                      tooltip: boat.areDriveControlsEnabled
                          ? 'Engage anchor hold'
                          : (boat.controlDisabledReason ?? 'Not connected'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.anchor, size: 16, color: p.warnAmber),
                          const SizedBox(width: RivSweepTheme.space8),
                          Text('Anchor', style: p.button.copyWith(fontSize: 13)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _navRailItem(int index, IconData icon, String label) {
    final p = RivSweepTheme.of(context);
    final isSelected = _selectedTab == index && _isInspectorOpen;
    return LiquidGlassButton(
      width: 68,
      padding: const EdgeInsets.symmetric(
        vertical: RivSweepTheme.space8,
        horizontal: RivSweepTheme.space4,
      ),
      borderRadius: RivSweepTheme.borderCard,
      isSelected: isSelected,
      activeColor: p.infoBlue,
      tooltip: '$label panel',
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() {
          _selectedTab = index;
          _isInspectorOpen = true;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 20,
            color: isSelected ? p.infoBlue : p.textSecondary,
          ),
          const SizedBox(height: RivSweepTheme.space4),
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: p.headerLabel.copyWith(
              color: isSelected ? p.infoBlueText : p.textSecondary,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
