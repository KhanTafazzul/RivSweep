import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/boat_provider.dart';
import '../services/crypto_service.dart';
import '../services/websocket_service.dart';
import '../widgets/liquid_glass.dart';

/// Dedicated Full-Screen Boat Connection, Wi-Fi, Security & Operator Settings Page
/// (Parts B1, B5, C8, E1, E4, F1, F2, G1).
class ConnectionPage extends StatefulWidget {
  const ConnectionPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const ConnectionPage());
  }

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  late final TextEditingController _boatNameController;
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final TextEditingController _pskController;
  late final TextEditingController _ownerMobileController;
  late final TextEditingController _ownerNameController;
  bool _obscureWifiPass = true;
  bool _obscurePsk = true;
  bool _showAdvancedCrypto = false;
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
    boat.refreshWifiSsid();
  }

  @override
  void dispose() {
    _boatNameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    _pskController.dispose();
    _ownerNameController.dispose();
    _ownerMobileController.dispose();
    super.dispose();
  }

  Future<void> _openSystemWifiSettings() async {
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
        accentColor: LiquidGlassTheme.accentCyanNav,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final isConnected = boat.hasLiveFeed;
    final isConnecting =
        boat.connectionStatus == ConnectionStatus.searching ||
        boat.connectionStatus == ConnectionStatus.connecting;
    final bool hasPass = boat.softApPass.trim().isNotEmpty;
    final String displayPass = hasPass
        ? (_obscureWifiPass ? '••••••••••••' : boat.softApPass)
        : 'Not generated yet (tap Generate)';
    final String currentSsid = boat.detectedWifiSsid ?? 'Not detected';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: Colors.black.withOpacity(0.18),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(26),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // Header
                      Row(
                        children: [
                          LiquidGlassLens(
                            variant: LiquidGlassVariant.crystalOrb,
                            width: 42,
                            height: 42,
                            borderRadius: BorderRadius.circular(14),
                            accentColor: LiquidGlassTheme.accentRiverOlive,
                            child: const Center(
                              child: Icon(Icons.wifi_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 22),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RIVSWEEP CONNECTION & SETTINGS',
                                  style: LiquidGlassTheme.appTitle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Boat Wi-Fi Onboarding, Link Encryption & Operator Profile',
                                  style: LiquidGlassTheme.body,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          LiquidGlassOrb(
                            size: 38,
                            onTap: () => Navigator.of(context).pop(),
                            tooltip: 'Close Connection Page',
                            child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Scrollable Body
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // STEP 1: Join Boat Wi-Fi SoftAP
                              LiquidGlassLens(
                                variant: LiquidGlassVariant.recessedWell,
                                borderRadius: BorderRadius.circular(18),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'STEP 1 — JOIN BOAT WI-FI',
                                            style: TextStyle(
                                              color: LiquidGlassTheme.accentRiverOlive,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                              letterSpacing: 0.6,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: boat.isOnBoatWifi
                                                ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.22)
                                                : Colors.white.withOpacity(0.08),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            boat.isOnBoatWifi ? 'Boat Wi-Fi Active' : 'Wi-Fi: $currentSsid',
                                            style: TextStyle(
                                              color: boat.isOnBoatWifi
                                                  ? LiquidGlassTheme.accentRiverOlive
                                                  : LiquidGlassTheme.textSecondary,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        const Icon(Icons.wifi_tethering, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                                        const SizedBox(width: 8),
                                        const Text('Boat Wi-Fi: ', style: TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 12)),
                                        Expanded(
                                          child: Text(
                                            boat.softApSsid,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12.5,
                                              fontFamily: 'monospace',
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        LiquidGlassOrb(
                                          size: 28,
                                          tooltip: 'Re-check connected Wi-Fi SSID',
                                          onTap: () => boat.refreshWifiSsid(),
                                          child: const Icon(Icons.refresh_rounded, size: 14, color: Colors.white70),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(Icons.lock_outline, size: 16, color: LiquidGlassTheme.textMuted),
                                        const SizedBox(width: 8),
                                        const Text('Password: ', style: TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 12)),
                                        Expanded(
                                          child: Text(
                                            displayPass,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                              fontFamily: 'monospace',
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (hasPass)
                                          LiquidGlassOrb(
                                            size: 28,
                                            tooltip: _obscureWifiPass ? 'Reveal Boat Wi-Fi password' : 'Hide password',
                                            onTap: () => setState(() => _obscureWifiPass = !_obscureWifiPass),
                                            child: Icon(
                                              _obscureWifiPass ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                              size: 14,
                                              color: Colors.white70,
                                            ),
                                          ),
                                        const SizedBox(width: 4),
                                        LiquidGlassButton(
                                          height: 28,
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          borderRadius: BorderRadius.circular(8),
                                          tooltip: 'Generate unique per-boat passphrase',
                                          onTap: () => boat.generatePerBoatPassphrase(),
                                          child: const Text('GENERATE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: LiquidGlassTheme.accentCyanNav)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: LiquidGlassButton(
                                            height: 42,
                                            borderRadius: BorderRadius.circular(12),
                                            borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.5),
                                            onTap: _openSystemWifiSettings,
                                            child: const Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(Icons.settings_rounded, size: 16, color: LiquidGlassTheme.accentCyanNav),
                                                SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    'OPEN WI-FI SETTINGS',
                                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (!kIsWeb && Platform.isWindows && !boat.isOnBoatWifi) ...[
                                          const SizedBox(width: 8),
                                          LiquidGlassButton(
                                            height: 42,
                                            borderRadius: BorderRadius.circular(12),
                                            borderColor: LiquidGlassTheme.accentRiverOlive,
                                            onTap: () => boat.joinBoatWifiWindows(),
                                            child: const Text('AUTO-JOIN', style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontWeight: FontWeight.bold, fontSize: 11)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // STEP 2: Boat Naming, WebSocket & AES-256-CBC Security
                              LiquidGlassLens(
                                variant: LiquidGlassVariant.recessedWell,
                                borderRadius: BorderRadius.circular(18),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'STEP 2 — BOAT IDENTITY, WEBSOCKET & SECURITY',
                                      style: TextStyle(
                                        color: LiquidGlassTheme.accentRiverOlive,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    LiquidGlassInput(
                                      controller: _boatNameController,
                                      label: 'Boat Name on Connect',
                                      onChanged: (val) => boat.setBoatName(val),
                                      trailing: const Icon(Icons.directions_boat_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 3,
                                          child: LiquidGlassInput(
                                            controller: _ipController,
                                            label: 'Boat IP Address',
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 1,
                                          child: LiquidGlassInput(
                                            controller: _portController,
                                            label: 'Port',
                                            keyboardType: TextInputType.number,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    // Automatic Hardware AES-256-CBC Encryption Status (No User Entry Required)
                                    Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.10),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: boat.isEncrypted
                                              ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.45)
                                              : Colors.white24,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                boat.isEncrypted ? Icons.verified_user_rounded : Icons.shield_outlined,
                                                size: 16,
                                                color: boat.isEncrypted
                                                    ? LiquidGlassTheme.accentRiverOlive
                                                    : LiquidGlassTheme.textMuted,
                                              ),
                                              const SizedBox(width: 8),
                                              const Expanded(
                                                child: Text(
                                                  'Link encrypted',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: boat.isEncrypted
                                                      ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.20)
                                                      : Colors.white.withOpacity(0.08),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: boat.isEncrypted
                                                        ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.65)
                                                        : Colors.white24,
                                                  ),
                                                ),
                                                child: Text(
                                                  boat.isEncrypted ? 'AUTO ACTIVE' : 'PLAIN JSON',
                                                  style: TextStyle(
                                                    color: boat.isEncrypted
                                                        ? LiquidGlassTheme.accentRiverOlive
                                                        : LiquidGlassTheme.textSecondary,
                                                    fontSize: 9.5,
                                                    height: 1.1,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          const Text(
                                            'Telemetry and control frames are automatically encrypted between GCS and RivSweep.',
                                            style: LiquidGlassTheme.body,
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              LiquidGlassButton(
                                                height: 30,
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                borderRadius: BorderRadius.circular(9),
                                                borderColor: Colors.white24,
                                                onTap: () => setState(() => _showAdvancedCrypto = !_showAdvancedCrypto),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      _showAdvancedCrypto ? Icons.expand_less : Icons.tune_rounded,
                                                      size: 13,
                                                      color: LiquidGlassTheme.accentCyanNav,
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      _showAdvancedCrypto ? 'HIDE DEBUG DETAILS' : 'DEBUG CIPHER DETAILS',
                                                      style: const TextStyle(
                                                        color: LiquidGlassTheme.textSecondary,
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (_showAdvancedCrypto) ...[
                                            const SizedBox(height: 8),
                                            const Text(
                                              'Protocol: AES-256-CBC (compatible with installed hardware; AEAD AES-256-GCM migration evaluated in docs/SECURITY_CIPHER_DECISION.md).',
                                              style: TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 10),
                                            ),
                                            const SizedBox(height: 8),
                                            LiquidGlassInput(
                                              controller: _pskController,
                                              label: 'AES-256 Pre-Shared Key (Auto-Managed)',
                                              obscureText: _obscurePsk,
                                              onChanged: (val) => boat.setPreSharedKey(val),
                                              trailing: LiquidGlassOrb(
                                                size: 32,
                                                onTap: () => setState(() => _obscurePsk = !_obscurePsk),
                                                child: Icon(
                                                  _obscurePsk ? Icons.visibility_off : Icons.visibility,
                                                  color: LiquidGlassTheme.textSecondary,
                                                  size: 16,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            LiquidGlassSwitchRow(
                                              title: 'Enable AES-256-CBC Encryption',
                                              subtitle: 'Recommended ON for encrypted telemetry & control frames',
                                              value: boat.isEncrypted,
                                              activeColor: LiquidGlassTheme.accentRiverOlive,
                                              onChanged: (val) => boat.toggleEncryption(val),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // STEP 3: Operator Settings & Masked Phone (Part C8)
                              LiquidGlassLens(
                                variant: LiquidGlassVariant.recessedWell,
                                borderRadius: BorderRadius.circular(18),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'OPERATOR SETTINGS (MASKED PHONE)',
                                            style: LiquidGlassTheme.sectionHeader,
                                          ),
                                        ),
                                        LiquidGlassButton(
                                          height: 28,
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () => setState(() => _showOwnerPhoneEdit = !_showOwnerPhoneEdit),
                                          child: Text(_showOwnerPhoneEdit ? 'DONE' : 'EDIT', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: LiquidGlassTheme.accentCyanNav)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Owner: ${boat.ownerName} • Phone: ${BoatCryptoService.maskPhoneNumber(boat.ownerMobile)}',
                                      style: LiquidGlassTheme.body,
                                    ),
                                    if (_showOwnerPhoneEdit) ...[
                                      const SizedBox(height: 10),
                                      LiquidGlassInput(
                                        controller: _ownerNameController,
                                        label: 'Operator Name',
                                        onChanged: (v) => boat.setOwnerProfile(name: v),
                                      ),
                                      const SizedBox(height: 8),
                                      LiquidGlassInput(
                                        controller: _ownerMobileController,
                                        label: 'Operator Phone (Displayed Masked)',
                                        keyboardType: TextInputType.phone,
                                        onChanged: (v) => boat.setOwnerProfile(mobile: v),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // STEP 4: Offline UI Demo Mode
                              LiquidGlassLens(
                                variant: LiquidGlassVariant.recessedWell,
                                borderRadius: BorderRadius.circular(18),
                                accentColor: boat.isDemoMode ? LiquidGlassTheme.accentDemoPurple : null,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: LiquidGlassSwitchRow(
                                  leadingIcon: Icons.smart_toy_outlined,
                                  title: 'Offline UI Demo Mode',
                                  subtitle: 'Simulated RivSweep GPS & telemetry preview without hardware',
                                  value: boat.isDemoMode,
                                  activeColor: LiquidGlassTheme.accentDemoPurple,
                                  onChanged: (val) => boat.toggleDemoMode(val),
                                ),
                              ),
                              if (boat.connectionError != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: LiquidGlassTheme.accentCoralDanger.withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: LiquidGlassTheme.accentCoralDanger),
                                  ),
                                  child: Text(
                                    boat.connectionError!,
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Connect / Disconnect Action Button (gated by SSID detection — Part B5)
                      LiquidGlassButton(
                        width: double.infinity,
                        height: 50,
                        borderRadius: BorderRadius.circular(14),
                        isDisabled: !isConnected && (isConnecting || !boat.canStartWifiConnect),
                        tooltip: (!isConnected && !boat.canStartWifiConnect)
                            ? 'Join Boat Wi-Fi ("${boat.softApSsid}") before connecting'
                            : null,
                        backgroundColor: isConnected
                            ? LiquidGlassTheme.accentCoralDanger.withOpacity(0.26)
                            : (isConnecting
                                ? LiquidGlassTheme.accentAmberWarn.withOpacity(0.24)
                                : LiquidGlassTheme.accentRiverOlive.withOpacity(0.26)),
                        borderColor: isConnected
                            ? LiquidGlassTheme.accentCoralDanger
                            : (isConnecting ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentRiverOlive),
                        onTap: (!isConnected && (isConnecting || !boat.canStartWifiConnect))
                            ? null
                            : () {
                                final trimmedName = _boatNameController.text.trim();
                                if (trimmedName.isNotEmpty) {
                                  boat.setBoatName(trimmedName);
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
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            else
                              Icon(
                                isConnected ? Icons.link_off_rounded : Icons.link_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                isConnected
                                    ? 'DISCONNECT FROM RIVSWEEP'
                                    : (isConnecting
                                        ? 'CONNECTING TO BOAT...'
                                        : (boat.canStartWifiConnect
                                            ? (boat.connectionError != null ? 'RETRY CONNECT' : 'CONNECT TO RIVSWEEP')
                                            : 'JOIN BOAT WI-FI TO CONNECT')),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  letterSpacing: 0.5,
                                ),
                                overflow: TextOverflow.ellipsis,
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
}
