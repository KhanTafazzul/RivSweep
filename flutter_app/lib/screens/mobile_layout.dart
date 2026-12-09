import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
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
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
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
                  child: Row(
                    children: [
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HudBrandCluster(compact: true),
                              SizedBox(width: 4),
                              HudConnectionPill(compact: true),
                              SizedBox(width: 4),
                              HudMaxLimitPill(compact: true),
                              HudAppUpdatePill(compact: true),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      DynamicRthPill(
                        isRthActive: boat.telemetry.mode == 'RTH',
                        isDisabled: !boat.areDriveControlsEnabled,
                        disabledReason: boat.controlDisabledReason,
                        onTap: () => boat.toggleRth(),
                        compact: true,
                      ),
                      const SizedBox(width: 4),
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
                      ? 'Cycle conveyor (FWD / Stop conveyor / REV)'
                      : (boat.controlDisabledReason ?? 'Not connected'),
                  borderRadius: BorderRadius.circular(14),
                  isSelected: boat.telemetry.conveyor != 0,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cleaning_services_outlined, size: 14, color: LiquidGlassTheme.accentRiverOlive),
                      const SizedBox(width: 4),
                      Text(
                        boat.telemetry.conveyor == 1
                            ? 'FWD'
                            : (boat.telemetry.conveyor == -1 ? 'REV' : 'Stop conveyor'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (boat.telemetry.mode == 'ANCHOR')
                  LiquidGlassHoldButton(
                    isDisabled: !boat.areDriveControlsEnabled,
                    accentColor: LiquidGlassTheme.accentAmberWarn,
                    borderRadius: BorderRadius.circular(14),
                    height: 34,
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Hold 1.5s to release anchor'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    onConfirmed: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.anchor, size: 14, color: LiquidGlassTheme.accentAmberWarn),
                        SizedBox(width: 4),
                        Text(
                          'HOLD RELEASE',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                        ),
                      ],
                    ),
                  )
                else
                  LiquidGlassButton(
                    onTap: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                    isDisabled: !boat.areDriveControlsEnabled,
                    activeColor: LiquidGlassTheme.accentAmberWarn,
                    borderRadius: BorderRadius.circular(14),
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Engage anchor hold'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.anchor, size: 14, color: LiquidGlassTheme.accentAmberWarn),
                        SizedBox(width: 4),
                        Text(
                          'ANCHOR',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: Colors.white),
                        ),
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
                        items: const ['DRIVE', 'MISSION', 'LOGS', 'FIRMWARE'],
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
