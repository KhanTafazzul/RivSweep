import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/glass_control_dock.dart';
import '../widgets/hud_pills.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/map_view.dart';

class DesktopLayout extends StatefulWidget {
  const DesktopLayout({super.key});

  @override
  State<DesktopLayout> createState() => _DesktopLayoutState();
}

class _DesktopLayoutState extends State<DesktopLayout> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final mission = context.watch<MissionProvider>();
    final p = RivSweepTheme.of(context);
    final screenW = MediaQuery.of(context).size.width;
    final bool isNarrowDesktop = screenW < 1260;

    return Scaffold(
      backgroundColor: p.canvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Bleed 100% Viewport Map Canvas
          const Positioned.fill(
            child: RiverMapView(
              rightClusterInset: 416.0,
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Safety Alert Banner
          const HudSafetyAlertBanner(top: 88, left: 12, right: 416),

          // 3. Top Floating Header (H1-H7, 48dp touch targets)
          Positioned(
            top: RivSweepTheme.space12,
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
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HudBrandCluster(compact: isNarrowDesktop),
                              const SizedBox(width: RivSweepTheme.space8),
                              HudConnectionPill(compact: isNarrowDesktop),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: RivSweepTheme.space8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                HudTelemetryRow(compact: isNarrowDesktop),
                                const SizedBox(width: RivSweepTheme.space8),
                                HudMaxLimitPill(compact: isNarrowDesktop),
                                HudAppUpdatePill(compact: isNarrowDesktop),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DynamicRthPill(
                                isRthActive: boat.telemetry.mode == 'RTH',
                                isDisabled: !boat.areDriveControlsEnabled,
                                disabledReason: boat.controlDisabledReason,
                                onTap: () => boat.toggleRth(),
                                compact: isNarrowDesktop,
                              ),
                              const SizedBox(width: RivSweepTheme.space8),
                              DynamicStopStartPill(
                                isStopped: boat.telemetry.mode == 'STOP',
                                isPaused: mission.missionStatus == MissionStatus.paused,
                                onTap: () {
                                  mission.pauseMission(boat);
                                  boat.emergencyStop();
                                },
                                compact: isNarrowDesktop,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // 4. Right Floating Control Dock (Width 392px)
          Positioned(
            top: 92,
            right: RivSweepTheme.space12,
            bottom: RivSweepTheme.space12,
            width: 392,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: RivSweepTheme.borderPanel,
              child: GlassControlDock(
                selectedTab: _selectedTab,
                onTabChanged: (idx) => setState(() => _selectedTab = idx),
                showSegmentedHeader: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
