import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import 'liquid_glass.dart';
import 'connection_modal.dart';

class FirstRunSetupDialog extends StatefulWidget {
  const FirstRunSetupDialog({super.key});

  /// Checks if initial setup has already been completed, and opens the wizard if not.
  static Future<void> checkAndShow(BuildContext context) async {
    // USB flashing setup wizard is desktop-only (Windows, macOS, Linux).
    // On Android tablets/phones, connections are made wirelessly over Wi-Fi.
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      return;
    }
    try {
      final dir = await getApplicationSupportDirectory();
      final flagFile = File(p.join(dir.path, 'setup_wizard_completed.flag'));
      if (!flagFile.existsSync()) {
        if (context.mounted && Navigator.maybeOf(context) != null) {
          showDialog(
            context: context,
            barrierDismissible: true,
            barrierColor: Colors.black.withOpacity(0.65),
            builder: (_) => const FirstRunSetupDialog(),
          );
        }
      }
    } catch (e) {
      debugPrint('[FirstRunSetupDialog] Check error: $e');
    }
  }

  /// Manually shows the setup wizard from settings.
  static void show(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const FirstRunSetupDialog(),
    );
  }

  @override
  State<FirstRunSetupDialog> createState() => _FirstRunSetupDialogState();
}

class _FirstRunSetupDialogState extends State<FirstRunSetupDialog> {
  int _currentStep = 1;

  // COM Ports & Flashing State
  List<UsbComPort> _ports = [];
  UsbComPort? _selectedPort;
  int _selectedBaud = 921600;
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
    if (!Platform.isWindows) return;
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

      final success = await UsbFlashService.instance.flashFactoryFirmware(
        port: _selectedPort!.port,
        baud: _selectedBaud,
        release: latest,
        onProgress: (prog, line) {
          if (mounted) {
            setState(() {
              if (prog >= 0) {
                _flashProgress = prog;
              }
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
            _statusMessage = 'Initial Firmware Installed! All future updates will work wirelessly over Wi-Fi.';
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
    // Bounded strictly by available viewport height so it fits any DPI scale (100%, 125%, 150%)
    final dialogWidth = (size.width - 32.0).clamp(320.0, 700.0);
    final dialogHeight = (size.height - 32.0).clamp(380.0, 620.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LiquidGlassContainer(
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.all(16),
        customBorderColor: Colors.white.withOpacity(0.18),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              // Top Bar & Logo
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
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'USB is only required once. All future updates are 100% wireless.',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.65),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                    tooltip: 'Skip Setup & Enter App',
                    onPressed: _markSetupComplete,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Step Indicator Pills
              Row(
                children: [
                  _stepIndicator(1, 'STEP 1: USB INITIAL FLASH', _currentStep == 1, _flashSucceeded),
                  const SizedBox(width: 8),
                  _stepIndicator(2, 'STEP 2: BOAT WI-FI CONNECT', _currentStep == 2, boat.hasLiveFeed),
                ],
              ),
              const SizedBox(height: 16),

              // Step Content Area (Scrollable)
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: _currentStep == 1 ? _buildStep1Usb(context) : _buildStep2Wifi(context, boat),
                ),
              ),

              const SizedBox(height: 14),

              // Navigation Bottom Row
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
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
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
                      backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.25),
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
    final col = isDone ? LiquidGlassTheme.accentRiverOlive : (isActive ? LiquidGlassTheme.accentCyanNav : Colors.white38);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? col.withOpacity(0.15) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isActive ? col : Colors.white12, width: 1.2),
        ),
        child: Row(
          children: [
            Icon(isDone ? Icons.check_circle : Icons.circle_outlined, size: 14, color: col),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: col,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1Usb(BuildContext context) {
    if (!Platform.isWindows) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: LiquidGlassTheme.accentCyanNav),
                SizedBox(width: 10),
                Text('ONE-TIME USB FLASH (WINDOWS PC ONLY)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Initial blank-chip installation of the factory firmware is performed once using the Windows desktop app via USB cable. Once flashed, your ESP32 has dual-bank OTA enabled and all future updates happen 100% wirelessly over Wi-Fi right from this Android device.\n\nIf your boat already has the firmware installed, proceed directly to Wi-Fi setup below.',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, height: 1.45),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: LiquidGlassButton(
                onTap: () => setState(() => _currentStep = 2),
                borderRadius: BorderRadius.circular(12),
                backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                borderColor: LiquidGlassTheme.accentRiverOlive,
                child: const Center(
                  child: Text('PROCEED TO WI-FI SETUP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // USB Ports & Baud Rate Selection Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('1. DETECTED USB SERIAL PORTS', style: LiquidGlassTheme.sectionHeader),
                  if (_isLoadingPorts)
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: LiquidGlassTheme.accentCyanNav))
                  else
                    InkWell(
                      onTap: _refreshPorts,
                      child: const Row(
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

              // Dropdown
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white24),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<UsbComPort>(
                    isExpanded: true,
                    dropdownColor: const Color(0xFF1B2228),
                    value: _ports.any((p) => p.port == _selectedPort?.port)
                        ? _ports.firstWhere((p) => p.port == _selectedPort?.port)
                        : (_ports.isNotEmpty ? _ports.first : null),
                    items: _ports.map((p) => DropdownMenuItem(
                      value: p,
                      child: Text(
                        p.friendlyName,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
                      ),
                    )).toList(),
                    onChanged: _isFlashing ? null : (val) => setState(() => _selectedPort = val),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  const Text('Flashing Baud Rate:', style: TextStyle(color: Colors.white70, fontSize: 11)),
                  const SizedBox(width: 10),
                  ChoiceChip(
                    label: const Text('921600 (High Speed)', style: TextStyle(fontSize: 10.5)),
                    selected: _selectedBaud == 921600,
                    onSelected: (sel) => setState(() => _selectedBaud = 921600),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('115200 (Safe)', style: TextStyle(fontSize: 10.5)),
                    selected: _selectedBaud == 115200,
                    onSelected: (sel) => setState(() => _selectedBaud = 115200),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Primary 50px Action Button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: LiquidGlassButton(
            onTap: _isFlashing ? null : _startUsbFlash,
            borderRadius: BorderRadius.circular(14),
            backgroundColor: _flashSucceeded
                ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.3)
                : LiquidGlassTheme.accentCyanNav.withOpacity(0.25),
            borderColor: _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isFlashing)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                else
                  Icon(_flashSucceeded ? Icons.check_circle : Icons.usb, size: 20, color: Colors.white),
                const SizedBox(width: 10),
                Text(
                  _isFlashing
                      ? 'INSTALLING INITIAL FIRMWARE...'
                      : (_flashSucceeded ? 'INITIAL FIRMWARE INSTALLED (RE-FLASH)' : 'INSTALL INITIAL FIRMWARE VIA USB'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Live Progress Bar & Status Text
        if (_isFlashing || _flashProgress > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _flashProgress,
              minHeight: 8,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation<Color>(
                _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _statusMessage,
                  style: TextStyle(
                    color: _flashSucceeded ? LiquidGlassTheme.accentRiverOlive : Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${(_flashProgress * 100).toStringAsFixed(0)}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],

        // Expandable Terminal Log
        Container(
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.4),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              ),
              if (_isLogExpanded)
                Container(
                  height: 120,
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Colors.white10)),
                  ),
                  child: ListView.builder(
                    reverse: true,
                    itemCount: _consoleLogs.length,
                    itemBuilder: (ctx, i) {
                      final revIdx = _consoleLogs.length - 1 - i;
                      return Text(
                        _consoleLogs[revIdx],
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 10,
                          fontFamily: 'monospace',
                        ),
                      );
                    },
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
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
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
              _credRow('Network SSID:', 'RiverBoat_Network', Icons.wifi),
              _credRow('Security Password:', 'rivercleaner', Icons.key),
              _credRow('Static IP Address:', '192.168.4.1', Icons.dns),
              _credRow('WebSocket Port:', '81 (AES-256 encrypted)', Icons.lock),
              _credRow('Wireless OTA Port:', '80 (Dual-Bank HTTP)', Icons.system_update_alt),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Live Connection Status Banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isConnected ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.18) : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isConnected ? LiquidGlassTheme.accentRiverOlive : Colors.white12),
          ),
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
                          ? 'Firmware: v${boat.telemetry.fwVer} | Latency: ${boat.latencyMs}ms | Battery: ${boat.telemetry.batteryPct.toStringAsFixed(0)}%'
                          : 'Ensure boat battery is plugged in and device is connected to "RiverBoat_Network".',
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
              child: SizedBox(
                height: 48,
                child: LiquidGlassButton(
                  onTap: () => ConnectionModal.show(context),
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentCyanNav,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.settings_ethernet, size: 16, color: LiquidGlassTheme.accentCyanNav),
                      SizedBox(width: 6),
                      Text('OPEN CONNECTION HUB', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 48,
                child: LiquidGlassButton(
                  onTap: () => boat.connect(),
                  borderRadius: BorderRadius.circular(12),
                  backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.2),
                  borderColor: LiquidGlassTheme.accentRiverOlive,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.refresh, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                      SizedBox(width: 6),
                      Text('TEST LINK NOW', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5)),
                    ],
                  ),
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
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
