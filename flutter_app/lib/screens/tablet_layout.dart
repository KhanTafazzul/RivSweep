import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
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
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: LiquidGlassTheme.glassCanvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Bleed Map Canvas
          Positioned.fill(
            child: RiverMapView(
              rightClusterInset: _isInspectorOpen ? 356.0 : 16.0,
              bottomClusterInset: 16.0,
            ),
          ),

          // 2. Sliding Glass Safety Alert Banner
          HudSafetyAlertBanner(
            top: topInset + 84,
            left: 96,
            right: _isInspectorOpen ? 360 : 12,
          ),

          // 3. Top Floating Liquid Glass Capsule (Lowered below transparent status bar, non-clipping)
          Positioned(
            top: topInset + 14,
            left: 10,
            right: 10,
            height: 62,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              alignment: Alignment.center,
              borderRadius: LiquidGlassTheme.radiusCapsule,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 960;
                  final row = Row(
                    children: [
                      const HudBrandCluster(compact: true),
                      const SizedBox(width: 6),
                      const HudConnectionPill(compact: true),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                HudTelemetryRow(compact: isCompact),
                                const SizedBox(width: 4),
                                const HudMaxLimitPill(compact: true),
                                const HudAppUpdatePill(compact: true),
                              ],
                            ),
                          ),
                        ),
                      ),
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
                  );
                  if (constraints.maxWidth < 940) {
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: SizedBox(width: 940, child: row),
                    );
                  }
                  return row;
                },
              ),
            ),
          ),

          // 4. Floating Left Glass Navigation Rail (4 Domains: DRIVE | MISSION | LOGS | FIRMWARE)
          Positioned(
            left: 10,
            top: topInset + 86,
            bottom: 20,
            width: 76,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  _navRailItem(0, Icons.gamepad_outlined, 'DRIVE'),
                  const SizedBox(height: 10),
                  _navRailItem(1, Icons.alt_route_rounded, 'MISSION'),
                  const SizedBox(height: 10),
                  _navRailItem(2, Icons.analytics_outlined, 'LOGS'),
                  const SizedBox(height: 10),
                  _navRailItem(3, Icons.memory_rounded, 'FIRMWARE'),
                  const Spacer(),
                  LiquidGlassOrb(
                    size: 42,
                    accentColor: LiquidGlassTheme.accentRiverOlive,
                    tooltip: _isInspectorOpen ? 'Collapse Inspector' : 'Expand Inspector',
                    onTap: () => setState(() => _isInspectorOpen = !_isInspectorOpen),
                    child: Icon(
                      _isInspectorOpen ? Icons.last_page : Icons.first_page,
                      color: LiquidGlassTheme.accentRiverOlive,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 5. Collapsible Floating Right Glass Inspector (Width 340px)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            top: topInset + 86,
            bottom: 16,
            right: _isInspectorOpen ? 10 : -350,
            width: 340,
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              borderRadius: LiquidGlassTheme.radiusOuterPanel,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: GlassControlDock(
                      selectedTab: _selectedTab,
                      onTabChanged: (idx) => setState(() => _selectedTab = idx),
                      showSegmentedHeader: true,
                      compact: true,
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: LiquidGlassOrb(
                      size: 28,
                      tooltip: 'Close Inspector',
                      onTap: () => setState(() => _isInspectorOpen = false),
                      child: const Icon(Icons.close, size: 15, color: LiquidGlassTheme.textSecondary),
                    ),
                  ),
                ],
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
                    borderRadius: BorderRadius.circular(16),
                    activeColor: LiquidGlassTheme.accentRiverOlive,
                    isSelected: boat.telemetry.conveyor != 0,
                    isDisabled: !boat.areDriveControlsEnabled,
                    tooltip: boat.areDriveControlsEnabled
                        ? 'Cycle conveyor (Forward / Stop conveyor / Reverse)'
                        : (boat.controlDisabledReason ?? 'Not connected'),
                    onTap: boat.areDriveControlsEnabled ? () => boat.cycleConveyor() : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cleaning_services_outlined, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                        const SizedBox(width: 6),
                        Text(
                          boat.telemetry.conveyor == 1
                              ? 'CONVEYOR: FWD'
                              : (boat.telemetry.conveyor == -1 ? 'CONVEYOR: REV' : 'Stop conveyor'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (boat.telemetry.mode == 'ANCHOR')
                    LiquidGlassHoldButton(
                      borderRadius: BorderRadius.circular(16),
                      accentColor: LiquidGlassTheme.accentAmberWarn,
                      isDisabled: !boat.areDriveControlsEnabled,
                      tooltip: boat.areDriveControlsEnabled
                          ? 'Hold 1.5s to RELEASE ANCHOR'
                          : (boat.controlDisabledReason ?? 'Not connected'),
                      onConfirmed: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.anchor, size: 16, color: LiquidGlassTheme.accentAmberWarn),
                          SizedBox(width: 6),
                          Text(
                            'HOLD TO RELEASE ANCHOR',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Colors.white),
                          ),
                        ],
                      ),
                    )
                  else
                    LiquidGlassButton(
                      onTap: boat.areDriveControlsEnabled ? () => boat.toggleAnchor() : null,
                      isDisabled: !boat.areDriveControlsEnabled,
                      borderRadius: BorderRadius.circular(16),
                      activeColor: LiquidGlassTheme.accentAmberWarn,
                      tooltip: boat.areDriveControlsEnabled
                          ? 'Engage anchor hold'
                          : (boat.controlDisabledReason ?? 'Not connected'),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.anchor, size: 16, color: LiquidGlassTheme.accentAmberWarn),
                          SizedBox(width: 6),
                          Text(
                            'ANCHOR HOLD',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Colors.white),
                          ),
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
    final isSelected = _selectedTab == index && _isInspectorOpen;
    return LiquidGlassButton(
      width: 62,
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      borderRadius: BorderRadius.circular(14),
      isSelected: isSelected,
      activeColor: LiquidGlassTheme.accentRiverOlive,
      tooltip: '$label Panel',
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
            color: isSelected ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textSecondary,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? Colors.white : LiquidGlassTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
