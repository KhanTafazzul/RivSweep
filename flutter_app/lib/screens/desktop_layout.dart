import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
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
    final screenW = MediaQuery.of(context).size.width;
    final bool isNarrowDesktop = screenW < 1260;

    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Bleed 100% Viewport Map Canvas
          const Positioned.fill(
            child: RiverMapView(
              rightClusterInset: 414.0,
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Glass Safety Alert Banner
          const HudSafetyAlertBanner(top: 80, left: 12, right: 414),

          // 3. Top Floating Liquid Glass Capsule (Height 62px, Zero Scrolling/Clipping)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            height: 62,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              alignment: Alignment.center,
              borderRadius: LiquidGlassTheme.radiusCapsule,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
                              const SizedBox(width: 6),
                              HudConnectionPill(compact: isNarrowDesktop),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                HudTelemetryRow(compact: isNarrowDesktop),
                                const SizedBox(width: 6),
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
                              const SizedBox(width: 6),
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

          // 4. Right Floating Glass Navigation & Control Dock (Width 390px)
          Positioned(
            top: 82,
            right: 12,
            bottom: 12,
            width: 390,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: LiquidGlassTheme.radiusOuterPanel,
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
