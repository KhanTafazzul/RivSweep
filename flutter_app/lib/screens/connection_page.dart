import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/boat_provider.dart';
import '../services/websocket_service.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/liquid_glass.dart';

/// Dedicated Boat Connection, Wi-Fi, Security & Operator Settings Modal
/// (Parts B1, B5, M1-M10, R1-R3, P1-P3).
class ConnectionPage extends StatefulWidget {
  const ConnectionPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const ConnectionPage());
  }

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  static const double _footerHeight = 76.0;

  late final TextEditingController _boatNameController;
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final TextEditingController _pskController;
  late final TextEditingController _ownerMobileController;
  late final TextEditingController _ownerNameController;
  final ScrollController _scrollController = ScrollController();

  bool _hasScrolled = false;
  bool _obscureWifiPass = true;
  bool _obscurePsk = true;
  bool _showOwnerPhoneEdit = false;

  @override
  void initState() {
    super.initState();
    final boat = context.read<BoatProvider>();
    _boatNameController = TextEditingController(text: boat.boatName);
    _ipController = TextEditingController(text: boat.ws.host);
    _portController = TextEditingController(text: boat.ws.port.toString());
    _pskController = TextEditingController(text: boat.crypto.presharedKey);
    _ownerNameController = TextEditingController(text: boat.ownerName);
    _ownerMobileController = TextEditingController(text: boat.ownerMobile);
    _scrollController.addListener(_onScroll);
    boat.refreshWifiSsid();
  }

  void _onScroll() {
    final scrolled = _scrollController.hasClients && _scrollController.offset > 2.0;
    if (scrolled != _hasScrolled && mounted) {
      setState(() => _hasScrolled = scrolled);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _boatNameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    _pskController.dispose();
    _ownerNameController.dispose();
    _ownerMobileController.dispose();
    super.dispose();
  }

  static bool isValidBoatName(String raw) {
    if (raw.isEmpty || raw.length > 24) return false;
    return raw == raw.trim();
  }

  bool _isStep2Complete(BoatProvider boat) {
    final nameOk = isValidBoatName(_boatNameController.text);
    final ipOk = _ipController.text.trim().isNotEmpty;
    final portOk = (int.tryParse(_portController.text.trim()) ?? 0) > 0;
    return boat.canStartWifiConnect && nameOk && ipOk && portOk;
  }

  Future<void> _openSystemWifiSettings() async {
    final p = RivSweepTheme.of(context);
    try {
      if (!kIsWeb && Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', 'ms-settings:network-wifi']);
        return;
      } else if (!kIsWeb && Platform.isAndroid) {
        final uri = Uri.parse('android.settings.WIFI_SETTINGS');
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      LiquidGlassToast.show(
        context,
        'Open system Wi-Fi settings and connect to your RivSweep Boat Wi-Fi network.',
        icon: Icons.wifi_rounded,
        accentColor: p.infoBlue,
      );
    }
  }

  Future<void> _openAdvancedSecurityDialog(BoatProvider boat) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (ctx) {
        final p = RivSweepTheme.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Material(
                    color: Colors.transparent,
                    child: LiquidGlassLens(
                      variant: LiquidGlassVariant.frostedSheet,
                      borderRadius: BorderRadius.circular(22),
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.security_rounded, color: p.infoBlue, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('Advanced link security', style: p.titleScreen),
                              ),
                              LiquidGlassOrb(
                                size: 48,
                                tooltip: 'Close',
                                onTap: () => Navigator.of(ctx).pop(),
                                child: Icon(Icons.close_rounded, color: p.textSecondary, size: 18),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Debug cipher: AES-256-CBC (installed hardware protocol; AEAD AES-256-GCM migration evaluated in docs/SECURITY_CIPHER_DECISION.md).',
                            style: p.secondary,
                          ),
                          const SizedBox(height: 12),
                          LiquidGlassInput(
                            controller: _pskController,
                            label: 'AES-256 pre-shared key',
                            technical: true,
                            obscureText: _obscurePsk,
                            onChanged: (val) => boat.setPreSharedKey(val),
                            trailing: LiquidGlassOrb(
                              size: 40,
                              tooltip: _obscurePsk ? 'Reveal pre-shared key' : 'Hide pre-shared key',
                              onTap: () {
                                setState(() => _obscurePsk = !_obscurePsk);
                                setModalState(() {});
                              },
                              child: Icon(
                                _obscurePsk ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                color: p.textSecondary,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          LiquidGlassSwitchRow(
                            title: 'Enable link encryption',
                            subtitle: 'Keep active for encrypted telemetry and control frames',
                            value: boat.isEncrypted,
                            activeColor: p.safeGreen,
                            onChanged: (val) {
                              boat.toggleEncryption(val);
                              setModalState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final boat = context.watch<BoatProvider>();
    final isConnected = boat.hasLiveFeed;
    final isConnecting =
        boat.connectionStatus == ConnectionStatus.searching ||
        boat.connectionStatus == ConnectionStatus.connecting;

    final bool step1Done = boat.canStartWifiConnect;
    final bool step2Done = _isStep2Complete(boat);
    final bool step3Done = isConnected;
    final int currentStepIndex = !step1Done ? 0 : (!step2Done ? 1 : 2);

    final bool hasPass = boat.softApPass.trim().isNotEmpty;
    final String displayPass = hasPass
        ? (_obscureWifiPass ? '••••••••••••' : boat.softApPass)
        : 'Not generated yet';
    final String currentSsid = boat.detectedWifiSsid ?? 'Not detected';
    final bool hasOperatorContact = boat.ownerMobile.trim().isNotEmpty;
    final String boatNameInput = _boatNameController.text;
    final bool boatNameValid = isValidBoatName(boatNameInput);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: p.canvasBg.withOpacity(0.28),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(24),
                  padding: const EdgeInsets.all(0),
                  child: Column(
                    children: [
                      // M3 Pinned Modal Header + M1 Three-Step Stepper
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                LiquidGlassLens(
                                  variant: LiquidGlassVariant.crystalOrb,
                                  width: 44,
                                  height: 44,
                                  borderRadius: BorderRadius.circular(14),
                                  accentColor: p.infoBlue,
                                  child: Center(
                                    child: Icon(Icons.wifi_rounded, color: p.infoBlueText, size: 22),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Connection & settings',
                                        style: p.titleScreen,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Boat Wi-Fi, link security and operator profile',
                                        style: p.secondary,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                LiquidGlassOrb(
                                  size: 48,
                                  onTap: () => Navigator.of(context).pop(),
                                  tooltip: 'Close settings',
                                  child: Icon(Icons.close_rounded, color: p.textSecondary, size: 20),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _buildStepper(
                              p: p,
                              step1Done: step1Done,
                              step2Done: step2Done,
                              step3Done: step3Done,
                              currentStepIndex: currentStepIndex,
                            ),
                          ],
                        ),
                      ),

                      // M3 Scroll shadow below pinned header
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: _hasScrolled ? 6 : 1,
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: p.hairlineDivider, width: 1),
                          ),
                          boxShadow: _hasScrolled
                              ? [
                                  BoxShadow(
                                    color: p.scrollShadow,
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                      ),

                      // Scrollable Body + M4 Bottom Padding for Pinned Footer
                      Expanded(
                        child: Stack(
                          children: [
                            SingleChildScrollView(
                              controller: _scrollController,
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(20, 14, 20, _footerHeight + 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // STEP 1: Join Wi-Fi
                                  _buildStep1WifiCard(
                                    p: p,
                                    boat: boat,
                                    currentSsid: currentSsid,
                                    hasPass: hasPass,
                                    displayPass: displayPass,
                                  ),
                                  const SizedBox(height: 14),

                                  // STEP 2: Identify boat
                                  _buildStep2IdentifyCard(
                                    p: p,
                                    boat: boat,
                                    step1Done: step1Done,
                                    boatNameValid: boatNameValid,
                                  ),
                                  const SizedBox(height: 14),

                                  // STEP 3: Operator contact (M9 / P1 - never show digits on main surface)
                                  _buildOperatorContactCard(
                                    p: p,
                                    boat: boat,
                                    hasOperatorContact: hasOperatorContact,
                                  ),
                                  const SizedBox(height: 14),

                                  // STEP 4: Offline UI Demo Mode (never clipped by M4 bottom padding)
                                  LiquidGlassLens(
                                    variant: LiquidGlassVariant.recessedWell,
                                    borderRadius: BorderRadius.circular(18),
                                    accentColor: boat.isDemoMode ? p.warnAmber : null,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    child: LiquidGlassSwitchRow(
                                      leadingIcon: Icons.smart_toy_outlined,
                                      title: 'Offline UI Demo Mode',
                                      subtitle: 'Simulated RivSweep GPS and telemetry preview without hardware',
                                      value: boat.isDemoMode,
                                      activeColor: p.warnAmber,
                                      onChanged: (val) => boat.toggleDemoMode(val),
                                    ),
                                  ),

                                  if (boat.connectionError != null) ...[
                                    const SizedBox(height: 12),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: p.faultRedFill,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: p.faultRed),
                                      ),
                                      child: Text(
                                        boat.connectionError!,
                                        style: p.secondary.copyWith(color: p.textPrimary),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // M4 Pinned Bottom Footer CTA
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                height: _footerHeight,
                                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                                decoration: BoxDecoration(
                                  color: p.panelSurface.withOpacity(0.98),
                                  border: Border(
                                    top: BorderSide(color: p.hairlineDivider, width: 1),
                                  ),
                                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                                ),
                                child: LiquidGlassButton(
                                  width: double.infinity,
                                  height: 48,
                                  borderRadius: BorderRadius.circular(14),
                                  isDisabled: !isConnected && (isConnecting || !step2Done),
                                  tooltip: (!isConnected && !step1Done)
                                      ? 'Join Boat Wi-Fi ("${boat.softApSsid}") before connecting'
                                      : (!isConnected && !step2Done ? 'Enter valid Boat name, IP, and port' : null),
                                  backgroundColor: isConnected
                                      ? p.faultRedFill
                                      : (isConnecting ? p.warnAmberFill : p.safeGreenFill),
                                  borderColor: isConnected
                                      ? p.faultRed
                                      : (isConnecting ? p.warnAmber : p.safeGreen),
                                  onTap: (!isConnected && (isConnecting || !step2Done))
                                      ? null
                                      : () {
                                          if (boatNameValid) {
                                            boat.setBoatName(_boatNameController.text);
                                          }
                                          if (isConnected) {
                                            boat.disconnectWebSocket();
                                            if (boat.isDemoMode) boat.toggleDemoMode(false);
                                          } else {
                                            boat.connectWebSocket(
                                              _ipController.text.trim(),
                                              int.tryParse(_portController.text.trim()) ?? 81,
                                            );
                                          }
                                        },
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (isConnecting)
                                        SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: p.warnAmberText,
                                          ),
                                        )
                                      else
                                        Icon(
                                          isConnected ? Icons.link_off_rounded : Icons.link_rounded,
                                          size: 20,
                                          color: p.textPrimary,
                                        ),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          isConnected
                                              ? 'Disconnect from RivSweep'
                                              : (isConnecting
                                                  ? 'Connecting to boat...'
                                                  : (step1Done
                                                      ? (boat.connectionError != null
                                                          ? 'Retry connect'
                                                          : 'Connect to RivSweep')
                                                      : 'Join Boat Wi-Fi to connect')),
                                          style: p.button,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepper({
    required RivSweepPalette p,
    required bool step1Done,
    required bool step2Done,
    required bool step3Done,
    required int currentStepIndex,
  }) {
    final steps = [
      ('Join Wi-Fi', step1Done),
      ('Identify boat', step2Done),
      ('Connect', step3Done),
    ];

    return Row(
      children: [
        for (int i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: steps[i - 1].$2 ? p.safeGreen : p.hairlineDivider,
              ),
            ),
          _StepperPill(
            index: i,
            label: steps[i].$1,
            completed: steps[i].$2,
            active: currentStepIndex == i && !steps[i].$2,
          ),
        ],
      ],
    );
  }

  Widget _buildStep1WifiCard({
    required RivSweepPalette p,
    required BoatProvider boat,
    required String currentSsid,
    required bool hasPass,
    required String displayPass,
  }) {
    final tone = boat.isOnBoatWifi ? RivSemanticTone.safeGreen : RivSemanticTone.neutralGrey;
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('STEP 1 — JOIN WI-FI', style: p.sectionLabel),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: p.fillFor(tone),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.accentFor(tone), width: 1.2),
                ),
                child: Text(
                  boat.isOnBoatWifi ? 'Boat Wi-Fi active' : 'Your phone\'s network: $currentSsid',
                  style: p.pill.copyWith(color: p.onFillTextFor(tone)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // M5 helper
          Text(
            'Your phone\'s network: $currentSsid. The boat uses 2.4 GHz. Your phone can stay on 5 GHz.',
            style: p.secondary,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.wifi_tethering_rounded, size: 18, color: p.safeGreenText),
              const SizedBox(width: 8),
              Text('Boat Wi-Fi: ', style: p.secondary),
              Expanded(
                child: SelectableText(
                  boat.softApSsid,
                  style: p.technical,
                ),
              ),
              const SizedBox(width: 8),
              // M6 labelled Rescan button
              LiquidGlassButton(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                borderRadius: BorderRadius.circular(10),
                tooltip: 'Rescan current Wi-Fi network',
                onTap: () => boat.refreshWifiSsid(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, size: 15, color: p.infoBlueText),
                    const SizedBox(width: 5),
                    Text('Rescan', style: p.pill.copyWith(color: p.infoBlueText)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: p.textSecondary),
              const SizedBox(width: 8),
              Text('Password: ', style: p.secondary),
              Expanded(
                child: Text(
                  displayPass,
                  style: p.technical,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasPass) ...[
                LiquidGlassOrb(
                  size: 40,
                  tooltip: _obscureWifiPass ? 'Reveal Boat Wi-Fi password' : 'Hide Boat Wi-Fi password',
                  onTap: () => setState(() => _obscureWifiPass = !_obscureWifiPass),
                  child: Icon(
                    _obscureWifiPass ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    size: 18,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                LiquidGlassOrb(
                  size: 40,
                  tooltip: 'Copy Boat Wi-Fi password',
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: boat.softApPass));
                    if (mounted) {
                      LiquidGlassToast.show(
                        context,
                        'Boat Wi-Fi password copied',
                        icon: Icons.copy_rounded,
                        accentColor: p.infoBlue,
                      );
                    }
                  },
                  child: Icon(Icons.copy_rounded, size: 17, color: p.textSecondary),
                ),
                const SizedBox(width: 6),
              ],
              // M7 Generate is primary when no password exists
              LiquidGlassButton(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                borderRadius: BorderRadius.circular(10),
                backgroundColor: !hasPass ? p.infoBlueFill : p.raisedSurface,
                borderColor: !hasPass ? p.infoBlue : p.rimLightEdge,
                tooltip: 'Generate unique per-boat passphrase',
                onTap: () => boat.generatePerBoatPassphrase(),
                child: Text(
                  'Generate',
                  style: p.pill.copyWith(
                    color: !hasPass ? p.textPrimary : p.infoBlueText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LiquidGlassButton(
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: p.infoBlue.withOpacity(0.65),
                  onTap: _openSystemWifiSettings,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.settings_rounded, size: 18, color: p.infoBlueText),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Open Wi-Fi settings',
                          style: p.button,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!kIsWeb && Platform.isWindows && !boat.isOnBoatWifi) ...[
                const SizedBox(width: 10),
                LiquidGlassButton(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  borderRadius: BorderRadius.circular(12),
                  borderColor: p.safeGreen,
                  backgroundColor: p.safeGreenFill,
                  onTap: () => boat.joinBoatWifiWindows(),
                  child: Text(
                    'Auto-join',
                    style: p.button.copyWith(color: p.safeGreenText),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep2IdentifyCard({
    required RivSweepPalette p,
    required BoatProvider boat,
    required bool step1Done,
    required bool boatNameValid,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('STEP 2 — IDENTIFY BOAT', style: p.sectionLabel),
          const SizedBox(height: 12),
          LiquidGlassInput(
            controller: _boatNameController,
            label: 'Boat name',
            maxLength: 24,
            helperText: boatNameValid
                ? 'Saved to the boat\'s memory. Applies after you connect.'
                : 'Must be 1–24 characters with no leading or trailing spaces',
            onChanged: (val) {
              setState(() {});
              if (isValidBoatName(val)) {
                boat.setBoatName(val);
              }
            },
            trailing: Icon(Icons.directions_boat_outlined, size: 18, color: p.infoBlueText),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: LiquidGlassInput(
                  controller: _ipController,
                  label: 'Boat IP address',
                  technical: true,
                  isDisabled: !step1Done,
                  helperText: !step1Done ? 'Join the boat\'s Wi-Fi to edit' : null,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: LiquidGlassInput(
                  controller: _portController,
                  label: 'Port',
                  technical: true,
                  isDisabled: !step1Done,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // M8 / P3 — Link encrypted status card; long-press or Advanced opens debug cipher dialog
          GestureDetector(
            onLongPress: () => _openAdvancedSecurityDialog(boat),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: boat.isEncrypted ? p.safeGreenFill : p.neutralGreyFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: boat.isEncrypted ? p.safeGreen.withOpacity(0.6) : p.rimLightEdge,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    boat.isEncrypted ? Icons.verified_user_rounded : Icons.shield_outlined,
                    size: 18,
                    color: boat.isEncrypted ? p.safeGreenText : p.neutralGreyText,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          boat.isEncrypted ? 'Link encrypted' : 'Link unencrypted',
                          style: p.body.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Hold or open Advanced to manage pre-shared keys',
                          style: p.secondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidGlassButton(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    borderRadius: BorderRadius.circular(10),
                    tooltip: 'Open Advanced security settings',
                    onTap: () => _openAdvancedSecurityDialog(boat),
                    child: Text('Advanced', style: p.pill.copyWith(color: p.infoBlueText)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperatorContactCard({
    required RivSweepPalette p,
    required BoatProvider boat,
    required bool hasOperatorContact,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('OPERATOR CONTACT', style: p.sectionLabel),
                    const SizedBox(height: 4),
                    // M9 & P1: Never show phone digits on main surface
                    Text(
                      hasOperatorContact ? 'Operator contact set' : 'Operator contact not set',
                      style: p.body,
                    ),
                  ],
                ),
              ),
              LiquidGlassButton(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _showOwnerPhoneEdit = !_showOwnerPhoneEdit),
                child: Text(
                  _showOwnerPhoneEdit ? 'Done' : 'Edit',
                  style: p.pill.copyWith(color: p.infoBlueText),
                ),
              ),
            ],
          ),
          if (_showOwnerPhoneEdit) ...[
            const SizedBox(height: 12),
            LiquidGlassInput(
              controller: _ownerNameController,
              label: 'Operator name',
              onChanged: (v) => boat.setOwnerProfile(name: v),
            ),
            const SizedBox(height: 10),
            LiquidGlassInput(
              controller: _ownerMobileController,
              label: 'Operator phone',
              keyboardType: TextInputType.phone,
              onChanged: (v) => boat.setOwnerProfile(mobile: v),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepperPill extends StatelessWidget {
  final int index;
  final String label;
  final bool completed;
  final bool active;

  const _StepperPill({
    required this.index,
    required this.label,
    required this.completed,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final Color borderColor = completed
        ? p.safeGreen
        : (active ? p.infoBlue : p.rimLightEdge);
    final Color fillColor = completed
        ? p.safeGreenFill
        : (active ? p.infoBlueFill : p.neutralGreyFill);
    final Color textColor = completed
        ? p.safeGreenText
        : (active ? p.infoBlueText : p.textSecondary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: active || completed ? 1.5 : 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (completed)
            Icon(Icons.check_rounded, size: 15, color: textColor)
          else
            Text(
              '${index + 1}',
              style: p.pill.copyWith(color: textColor, fontWeight: FontWeight.w600),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: p.pill.copyWith(color: textColor),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
