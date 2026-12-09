import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../screens/connection_page.dart';
import '../services/database_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import 'liquid_glass.dart';

/// Water-Droplet Liquid Glass First-Time Boat Setup Wizard (Desktop Windows USB + Wi-Fi).
class FirstRunSetupDialog extends StatefulWidget {
  const FirstRunSetupDialog({super.key});

  static Future<void> checkAndShow(BuildContext context) async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.environment.containsKey('FLUTTER_TEST'))) {
      return;
    }
    try {
      final dbFlag = await DatabaseService.instance.getSetting('setup_wizard_completed');
      if (dbFlag == 'true') return;
      final dir = await getApplicationSupportDirectory();
      final flagFile = File(p.join(dir.path, 'setup_wizard_completed.flag'));
      if (flagFile.existsSync()) {
        await DatabaseService.instance.saveSetting('setup_wizard_completed', 'true');
        return;
      }
      if (context.mounted && Navigator.maybeOf(context) != null) {
        show(context);
      }
    } catch (e) {
      debugPrint('[FirstRunSetupDialog] Check error: $e');
    }
  }

  static void show(BuildContext context) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close setup wizard',
      barrierColor: Colors.black.withOpacity(0.60),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => const Material(
        type: MaterialType.transparency,
        child: FirstRunSetupDialog(),
      ),
      transitionBuilder: (_, anim, __, child) {
        final curve = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curve),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<FirstRunSetupDialog> createState() => _FirstRunSetupDialogState();
}

class _FirstRunSetupDialogState extends State<FirstRunSetupDialog> {
  int _currentStep = 1;
  List<UsbComPort> _ports = [];
  UsbComPort? _selectedPort;
  int _baudIndex = 0; // 0 = 921600, 1 = 115200
  bool _isLoadingPorts = false;
  bool _isFlashing = false;
  double _flashProgress = 0.0;
  String _statusMessage = 'Connect your ESP32 via USB and select the COM port.';
  final List<String> _consoleLogs = [];
  bool _isLogExpanded = false;
  bool _flashSucceeded = false;

  @override
  void initState() {
    super.initState();
    _refreshPorts();
  }

  Future<void> _refreshPorts() async {
    if (kIsWeb || !Platform.isWindows) return;
    setState(() => _isLoadingPorts = true);
    final ports = await UsbFlashService.instance.discoverComPorts();
    if (mounted) {
      setState(() {
        _ports = ports;
        _isLoadingPorts = false;
        if (ports.isNotEmpty && (_selectedPort == null || !ports.any((p) => p.port == _selectedPort!.port))) {
          _selectedPort = ports.first;
        }
      });
    }
  }

  Future<void> _startUsbFlash() async {
    if (_selectedPort == null) {
      setState(() => _statusMessage = 'Please select a valid COM port first.');
      return;
    }

    setState(() {
      _isFlashing = true;
      _flashProgress = 0.05;
      _consoleLogs.clear();
      _flashSucceeded = false;
      _statusMessage = 'Fetching latest release assets from GitHub...';
    });

    try {
      final releases = await GithubReleaseService.instance.fetchReleases();
      final latest = releases.first;
      final baud = _baudIndex == 0 ? 921600 : 115200;

      final success = await UsbFlashService.instance.flashFactoryFirmware(
        port: _selectedPort!.port,
        baud: baud,
        release: latest,
        onProgress: (prog, line) {
          if (mounted) {
            setState(() {
              if (prog >= 0) _flashProgress = prog;
              _statusMessage = line;
              _consoleLogs.add(line);
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isFlashing = false;
          _flashSucceeded = success;
          if (success) {
            _flashProgress = 1.0;
            _statusMessage = 'Initial Firmware Installed! Future updates work wirelessly over Wi-Fi.';
          } else {
            _statusMessage = 'Flashing stopped or failed. Check USB cable and port.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isFlashing = false;
          _statusMessage = 'Error: $e';
          _consoleLogs.add('Exception: $e');
        });
      }
    }
  }

  Future<void> _markSetupComplete() async {
    await DatabaseService.instance.saveSetting('setup_wizard_completed', 'true');
    try {
      final dir = await getApplicationSupportDirectory();
      final flagFile = File(p.join(dir.path, 'setup_wizard_completed.flag'));
      await flagFile.writeAsString('completed');
    } catch (_) {}

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final size = MediaQuery.of(context).size;
    final dialogWidth = (size.width - 32.0).clamp(320.0, 700.0);
    final dialogHeight = (size.height - 32.0).clamp(380.0, 620.0);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: LiquidGlassLens(
          variant: LiquidGlassVariant.frostedSheet,
          borderRadius: BorderRadius.circular(24),
          padding: const EdgeInsets.all(16),
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              // Top Bar
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    padding: const EdgeInsets.all(4),
                    child: Image.asset('assets/logo/logo_white_bg.png', fit: BoxFit.contain),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FIRST-TIME BOAT SETUP WIZARD',
                          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 0.6),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'USB is only required once. All future updates are 100% wireless.',
                          style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassOrb(
                    size: 36,
                    tooltip: 'Skip Setup & Enter App',
                    onTap: _markSetupComplete,
                    child: const Icon(Icons.close, color: Colors.white70, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  _stepIndicator(1, 'STEP 1: USB INITIAL FLASH', _currentStep == 1, _flashSucceeded),
                  const SizedBox(width: 8),
                  _stepIndicator(2, 'STEP 2: BOAT WI-FI CONNECT', _currentStep == 2, boat.hasLiveFeed),
                ],
              ),
              const SizedBox(height: 16),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: _currentStep == 1 ? _buildStep1Usb(context) : _buildStep2Wifi(context, boat),
                ),
              ),

              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_currentStep == 2)
                    LiquidGlassButton(
                      onTap: () => setState(() => _currentStep = 1),
                      borderRadius: BorderRadius.circular(12),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: const Row(
                        children: [
                          Icon(Icons.arrow_back, size: 16, color: Colors.white70),
                          SizedBox(width: 6),
                          Text('BACK', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  else
                    const SizedBox.shrink(),

                  if (_currentStep == 1)
                    LiquidGlassButton(
                      onTap: () => setState(() => _currentStep = 2),
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
                      borderColor: LiquidGlassTheme.accentRiverOlive,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      child: Row(
                        children: [
                          Text(
                            _flashSucceeded ? 'CONTINUE TO WI-FI SETUP' : 'SKIP TO WI-FI (ALREADY FLASHED)',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward, size: 16, color: Colors.white),
                        ],
                      ),
                    )
                  else
                    LiquidGlassButton(
                      onTap: _markSetupComplete,
                      borderRadius: BorderRadius.circular(12),
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.26),
                      borderColor: LiquidGlassTheme.accentRiverOlive,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      child: const Row(
                        children: [
                          Icon(Icons.check_circle_rounded, size: 18, color: LiquidGlassTheme.accentRiverOlive),
                          SizedBox(width: 8),
                          Text('COMPLETE SETUP & ENTER GCS', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepIndicator(int stepNum, String title, bool isActive, bool isDone) {
    final col = isDone
        ? LiquidGlassTheme.accentRiverOlive
        : (isActive ? LiquidGlassTheme.accentCyanNav : Colors.white38);
    return Expanded(
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.recessedWell,
        borderRadius: BorderRadius.circular(10),
        accentColor: isActive ? col : null,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        child: Row(
          children: [
            Icon(isDone ? Icons.check_circle : Icons.circle_outlined, size: 14, color: col),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: col, fontSize: 10.5, fontWeight: FontWeight.bold, letterSpacing: 0.3),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1Usb(BuildContext context) {
    if (kIsWeb || !Platform.isWindows) {
      return LiquidGlassLens(
        variant: LiquidGlassVariant.recessedWell,
        borderRadius: BorderRadius.circular(14),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: LiquidGlassTheme.accentCyanNav),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ONE-TIME USB FLASH (WINDOWS PC ONLY)',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Initial blank-chip installation of factory firmware is performed once using the Windows desktop app via USB cable. Once flashed, dual-bank OTA lets future updates run wirelessly.',
              style: TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 12, height: 1.45),
            ),
            const SizedBox(height: 14),
            LiquidGlassButton(
              width: double.infinity,
              height: 46,
              onTap: () => setState(() => _currentStep = 2),
              borderRadius: BorderRadius.circular(12),
              backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
              borderColor: LiquidGlassTheme.accentRiverOlive,
              child: const Center(
                child: Text('PROCEED TO WI-FI SETUP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          borderRadius: BorderRadius.circular(14),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('1. DETECTED USB SERIAL PORTS', style: LiquidGlassTheme.sectionHeader),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    isDisabled: _isLoadingPorts,
                    onTap: _refreshPorts,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh, size: 14, color: LiquidGlassTheme.accentCyanNav),
                        SizedBox(width: 4),
                        Text('REFRESH PORTS', style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LiquidGlassDropdown<UsbComPort>(
                value: _selectedPort,
                items: _ports,
                labelBuilder: (p) => p.friendlyName,
                disabled: _isFlashing,
                onChanged: (val) => setState(() => _selectedPort = val),
              ),
              const SizedBox(height: 12),
              LiquidGlassSegmentedControl(
                selectedIndex: _baudIndex,
                items: const ['921600 (HIGH SPEED)', '115200 (SAFE)'],
                height: 40,
                activeColor: LiquidGlassTheme.accentCyanNav,
                onSelect: (idx) => setState(() => _baudIndex = idx),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        LiquidGlassButton(
          width: double.infinity,
          height: 50,
          isDisabled: _isFlashing,
          onTap: _startUsbFlash,
          borderRadius: BorderRadius.circular(14),
          backgroundColor: _flashSucceeded
              ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.28)
              : LiquidGlassTheme.accentCyanNav.withOpacity(0.24),
          borderColor: _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isFlashing)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              else
                Icon(_flashSucceeded ? Icons.check_circle : Icons.usb, size: 20, color: Colors.white),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  _isFlashing
                      ? 'INSTALLING INITIAL FIRMWARE...'
                      : (_flashSucceeded ? 'INITIAL FIRMWARE INSTALLED (RE-FLASH)' : 'INSTALL INITIAL FIRMWARE VIA USB'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        if (_isFlashing || _flashProgress > 0) ...[
          LiquidGlassProgressBar(
            value: _flashProgress,
            height: 7,
            activeColor: _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _statusMessage,
                  style: TextStyle(color: _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : Colors.white70, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${(_flashProgress * 100).toStringAsFixed(0)}%',
                style: LiquidGlassTheme.telemetryReadout.copyWith(fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],

        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          borderRadius: BorderRadius.circular(10),
          child: Column(
            children: [
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.terminal, size: 14, color: Colors.white60),
                        SizedBox(width: 6),
                        Text('FLASH TERMINAL OUTPUT', style: TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Icon(_isLogExpanded ? Icons.expand_less : Icons.expand_more, size: 16, color: Colors.white60),
                  ],
                ),
              ),
              if (_isLogExpanded)
                SizedBox(
                  height: 110,
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(8),
                    itemCount: _consoleLogs.length,
                    itemBuilder: (_, i) => Text(
                      _consoleLogs[_consoleLogs.length - 1 - i],
                      style: const TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 10, fontFamily: 'monospace'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStep2Wifi(BuildContext context, BoatProvider boat) {
    final isConnected = boat.hasLiveFeed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          borderRadius: BorderRadius.circular(14),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.wifi_tethering, size: 18, color: LiquidGlassTheme.accentRiverOlive),
                  SizedBox(width: 8),
                  Text('ESP32 SOFTAP NETWORK DETAILS', style: LiquidGlassTheme.sectionHeader),
                ],
              ),
              const SizedBox(height: 10),
              _credRow('Network SSID:', boat.softApSsid, Icons.wifi),
              _credRow(
                'Security Password:',
                boat.softApPass.trim().isNotEmpty ? '•••••••• (hidden — view in Settings)' : 'Generated during USB setup',
                Icons.key,
              ),
              _credRow('Static IP Address:', '192.168.4.1', Icons.dns),
              _credRow('WebSocket Port:', '81 (AES-256 encrypted)', Icons.lock),
              _credRow('Wireless OTA Port:', '80 (Dual-Bank HTTP)', Icons.system_update_alt),
            ],
          ),
        ),
        const SizedBox(height: 12),

        LiquidGlassLens(
          variant: LiquidGlassVariant.recessedWell,
          borderRadius: BorderRadius.circular(12),
          accentColor: isConnected ? LiquidGlassTheme.accentRiverOlive : null,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                isConnected ? Icons.check_circle : Icons.sensors_off,
                size: 20,
                color: isConnected ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isConnected ? 'LIVE BOAT CONNECTION ACTIVE' : 'WAITING FOR BOAT WEBSOCKET LINK',
                      style: TextStyle(
                        color: isConnected ? LiquidGlassTheme.accentRiverOlive : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isConnected
                          ? 'Firmware: v${boat.telemetry.fwVer} | Latency: ${boat.latencyMs}ms'
                          : 'Connect your device to "${boat.softApSsid}" Wi-Fi.',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        Row(
          children: [
            Expanded(
              child: LiquidGlassButton(
                height: 46,
                onTap: () => ConnectionPage.open(context),
                borderRadius: BorderRadius.circular(12),
                borderColor: LiquidGlassTheme.accentCyanNav,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.settings_ethernet, size: 16, color: LiquidGlassTheme.accentCyanNav),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text('OPEN CONNECTION HUB', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiquidGlassButton(
                height: 46,
                onTap: () => boat.connect(),
                borderRadius: BorderRadius.circular(12),
                backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.refresh, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text('TEST LINK NOW', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _credRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: Colors.white54),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}
