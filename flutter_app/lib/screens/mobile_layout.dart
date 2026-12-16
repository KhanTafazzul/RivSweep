import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/glass_control_dock.dart';
import '../widgets/hud_pills.dart';
import '../widgets/joystick_pad.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/map_view.dart';

class MobileLayout extends StatefulWidget {
  const MobileLayout({super.key});

  @override
  State<MobileLayout> createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<MobileLayout> {
  int _selectedTab = 0;
  final DraggableScrollableController _sheetController = DraggableScrollableController();

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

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
          const Positioned.fill(
            child: RiverMapView(
              rightClusterInset: 12.0,
              bottomClusterInset: 112.0,
            ),
          ),

          // 2. Sliding Safety Alert Banner
          HudSafetyAlertBanner(
            top: topInset + 104,
            left: 10,
            right: 10,
          ),

          // 3. Top Floating Liquid Glass HUD (Lowered cleanly below transparent status bar)
          Positioned(
            top: topInset + 12,
            left: 8,
            right: 8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Row 1: Brand / Wi-Fi / 100m Limit / Cockpit / RTH / STOP
                LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: LiquidGlassTheme.radiusCapsule,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const HudBrandCluster(compact: true),
                          const SizedBox(width: 6),
                          const HudConnectionPill(compact: true),
                          const SizedBox(width: 6),
                          const HudMaxLimitPill(compact: true),
                          const HudAppUpdatePill(compact: true),
                          const SizedBox(width: 6),
                          DynamicRthPill(
                            isRthActive: boat.telemetry.mode == 'RTH',
                            isDisabled: !boat.areDriveControlsEnabled,
                            disabledReason: boat.controlDisabledReason,
                            onTap: () => boat.toggleRth(),
                            compact: true,
                          ),
                          const SizedBox(width: 6),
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
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),

                // Row 2: Fitted Compact Telemetry Row (Zero Scrolling Clip)
                LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: LiquidGlassTheme.radiusCapsule,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: const SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: HudTelemetryRow(compact: true),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 4. Bottom-Left Water-Droplet Joystick Orb
          Positioned(
            left: 14,
            bottom: 112,
            child: LiquidGlassJoystick(
              size: 138,
              isDisabled: !boat.areDriveControlsEnabled || !boat.isArmed,
              disabledReason: !boat.areDriveControlsEnabled
                  ? (boat.controlDisabledReason ?? 'Not connected')
                  : 'Tap ARMED to drive',
              onDirectionChanged: (x, y) => boat.sendManualDrive(x, y),
            ),
          ),

          // Bottom-Right Quick Deck Orbs (Conveyor & Anchor)
          Positioned(
            right: 68,
            bottom: 112,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                LiquidGlassButton(
                  onTap: boat.areDriveControlsEnabled ? () => boat.cycleConveyor() : null,
                  isDisabled: !boat.areDriveControlsEnabled,
                  tooltip: boat.areDriveControlsEnabled
                      ? 'Cycle conveyor (Forward / Stop conveyor / Reverse)'
                      : (boat.controlDisabledReason ?? 'Not connected'),
                  borderRadius: RivSweepTheme.borderCard,
                  isSelected: boat.areDriveControlsEnabled && boat.telemetry.conveyor != 0,
                  activeColor: p.safeGreen,
                  padding: const EdgeInsets.symmetric(
                    horizontal: RivSweepTheme.space12,
                    vertical: RivSweepTheme.space8,
                  ),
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
                      const SizedBox(width: RivSweepTheme.space4),
                      Text(
                        boat.telemetry.conveyor == 1
                            ? 'Fwd'
                            : (boat.telemetry.conveyor == -1 ? 'Rev' : 'Stop conveyor'),
                        style: p.pill,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: RivSweepTheme.space8),
                if (boat.telemetry.mode == 'ANCHOR')
                  LiquidGlassHoldButton(
                    isDisabled: !boat.areDriveControlsEnabled,
                    accentColor: p.warnAmber,
                    borderRadius: RivSweepTheme.borderCard,
                    height: 36,
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Hold 1.5s to release anchor'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: RivSweepTheme.space12,
                      vertical: RivSweepTheme.space8,
                    ),
                    onConfirmed: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.anchor, size: 16, color: p.warnAmber),
                        const SizedBox(width: RivSweepTheme.space4),
                        Text('Release anchor', style: p.pill),
                      ],
                    ),
                  )
                else
                  LiquidGlassButton(
                    onTap: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                    isDisabled: !boat.areDriveControlsEnabled,
                    activeColor: p.warnAmber,
                    borderRadius: RivSweepTheme.borderCard,
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Engage anchor hold'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: RivSweepTheme.space12,
                      vertical: RivSweepTheme.space8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.anchor, size: 16, color: p.warnAmber),
                        const SizedBox(width: RivSweepTheme.space4),
                        Text('Anchor', style: p.pill),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // 5. Draggable Liquid Glass Bottom Sheet (Snap points: 14%, 48%, 86%)
          DraggableScrollableSheet(
            controller: _sheetController,
            initialChildSize: 0.14,
            minChildSize: 0.14,
            maxChildSize: 0.86,
            snap: true,
            snapSizes: const [0.14, 0.48, 0.86],
            builder: (context, scrollController) {
              return LiquidGlassLens(
                variant: LiquidGlassVariant.frostedSheet,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4.5,
                        margin: const EdgeInsets.only(top: 4, bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.38),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: LiquidGlassSegmentedControl(
                        selectedIndex: _selectedTab,
                        items: const ['Drive', 'Mission', 'Logs', 'Firmware'],
                        icons: const [
                          Icons.gamepad_outlined,
                          Icons.alt_route_rounded,
                          Icons.analytics_outlined,
                          Icons.memory_rounded,
                        ],
                        onSelect: (idx) {
                          setState(() => _selectedTab = idx);
                        },
                        height: 42,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: GlassControlDock(
                        selectedTab: _selectedTab,
                        onTabChanged: (idx) => setState(() => _selectedTab = idx),
                        showSegmentedHeader: false,
                        scrollController: scrollController,
                        compact: true,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
