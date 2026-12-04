import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../providers/mission_provider.dart';
import 'desktop_layout.dart';
import 'mobile_layout.dart';
import 'tablet_layout.dart';
import '../services/app_self_update_service.dart';
import '../widgets/first_run_setup_dialog.dart';
import '../widgets/app_update_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FocusNode _focusNode = FocusNode();
  final Set<LogicalKeyboardKey> _pressedKeys = {};
  Timer? _updateCheckTimer;

  @override
  void initState() {
    super.initState();
    // Request focus for keyboard driving controls on desktop/tablet
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      FirstRunSetupDialog.checkAndShow(context);
      _updateCheckTimer = Timer(const Duration(milliseconds: 700), () async {
        await AppSelfUpdateService.instance.clearStaleUpdateStateOnLaunch();
        if (mounted) {
          AppUpdateDialog.checkAndShow(context);
        }
      });
    });
  }

  @override
  void dispose() {
    _updateCheckTimer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event, BoatProvider boat, MissionProvider mission) {
    if (event is KeyDownEvent) {
      _pressedKeys.add(event.logicalKey);

      // Space -> Emergency Stop
      if (event.logicalKey == LogicalKeyboardKey.space) {
        boat.emergencyStop();
        return;
      }

      // R -> Return to Home
      if (event.logicalKey == LogicalKeyboardKey.keyR) {
        boat.returnToHome();
        return;
      }

      // M -> Cycle 4-Way Map Tile Style
      if (event.logicalKey == LogicalKeyboardKey.keyM) {
        mission.cycleMapStyleMode();
        return;
      }
    } else if (event is KeyUpEvent) {
      _pressedKeys.remove(event.logicalKey);
    }

    _computeKeyboardDrive(boat);
  }

  void _computeKeyboardDrive(BoatProvider boat) {
    double x = 0.0;
    double y = 0.0;

    // Forward
    if (_pressedKeys.contains(LogicalKeyboardKey.keyW) || _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
      y -= 1.0;
    }
    // Backward
    if (_pressedKeys.contains(LogicalKeyboardKey.keyS) || _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
      y += 1.0;
    }
    // Turn Left
    if (_pressedKeys.contains(LogicalKeyboardKey.keyA) || _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
      x -= 1.0;
    }
    // Turn Right
    if (_pressedKeys.contains(LogicalKeyboardKey.keyD) || _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
      x += 1.0;
    }

    boat.sendManualDrive(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.read<BoatProvider>();
    final mission = context.read<MissionProvider>();

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (event) => _handleKeyEvent(event, boat, mission),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Clean 3-tier responsive shell
          // 1. Computer / Desktop (width >= 960dp)
          if (constraints.maxWidth >= 960) {
            return const DesktopLayout();
          }
          // 2. Android Tablet (600dp <= width < 960dp)
          else if (constraints.maxWidth >= 600) {
            return const TabletLayout();
          }
          // 3. Android Phone (width < 600dp)
          else {
            return const MobileLayout();
          }
        },
      ),
    );
  }
}
