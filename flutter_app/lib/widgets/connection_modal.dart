import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/boat_provider.dart';
import '../services/websocket_service.dart';
import 'liquid_glass.dart';
import 'rth_route_test_dialog.dart';

class ConnectionModal extends StatefulWidget {
  const ConnectionModal({super.key});

  static Future<void> show(BuildContext context) async {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 600;
    if (isDesktop) {
      await showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: (size.height - 40).clamp(400.0, 720.0),
            ),
            child: const LiquidGlassContainer(
              borderRadius: BorderRadius.all(Radius.circular(24)),
              child: SingleChildScrollView(
                physics: BouncingScrollPhysics(),
                child: ConnectionModal(),
              ),
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: const LiquidGlassContainer(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            child: SingleChildScrollView(child: ConnectionModal()),
          ),
        ),
      );
    }
  }

  @override
  State<ConnectionModal> createState() => _ConnectionModalState();
}

class _ConnectionModalState extends State<ConnectionModal> {
  late TextEditingController _ipController;
  late TextEditingController _portController;
  late TextEditingController _pskController;
  bool _obscurePsk = true;

  @override
  void initState() {
    super.initState();
    final boat = context.read<BoatProvider>();
    _ipController = TextEditingController(text: boat.ws.host);
    _portController = TextEditingController(text: boat.ws.port.toString());
    _pskController = TextEditingController(text: boat.crypto.presharedKey);
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _pskController.dispose();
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
    } catch (e) {
      debugPrint('Failed to open wifi settings: $e');
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please connect to Wi-Fi SSID "RiverBoat_Network" in your system settings.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final isConnected = boat.isConnected;
    final isConnecting = boat.connectionStatus == ConnectionStatus.connecting;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2822),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF7FA688)),
                ),
                child: const Icon(Icons.wifi, color: Color(0xFF7FA688), size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BOAT CONNECTION HUB',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'Direct Offline SoftAP + Hardware AES-256-CBC',
                      style: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF8E959E)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(color: Color(0xFF252B32), height: 1),
          const SizedBox(height: 18),

          // STEP 1: Join Boat Wi-Fi
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF181C20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF252B32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'STEP 1 — JOIN BOAT WI-FI',
                      style: TextStyle(
                        color: Color(0xFF7FA688),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF252B32),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'SoftAP Mode',
                        style: TextStyle(color: Color(0xFF8E959E), fontSize: 10),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Icon(Icons.wifi_tethering, size: 16, color: Color(0xFF7FA688)),
                    SizedBox(width: 8),
                    Text(
                      'SSID: ',
                      style: TextStyle(color: Color(0xFF8E959E), fontSize: 12),
                    ),
                    Text(
                      'RiverBoat_Network',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Row(
                  children: [
                    Icon(Icons.lock_outline, size: 16, color: Color(0xFF8E959E)),
                    SizedBox(width: 8),
                    Text(
                      'Password: ',
                      style: TextStyle(color: Color(0xFF8E959E), fontSize: 12),
                    ),
                    Text(
                      'rivercleaner',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withOpacity(0.06),
                      side: BorderSide(color: Colors.white.withOpacity(0.18), width: 1.0),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _openSystemWifiSettings,
                    icon: const Icon(Icons.settings, size: 18, color: Colors.white70),
                    label: const Text(
                      'OPEN WI-FI SETTINGS (1-CLICK)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // STEP 2: WebSocket & Security
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF181C20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF252B32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'STEP 2 — WEBSOCKET & SECURITY',
                  style: TextStyle(
                    color: Color(0xFF7FA688),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _ipController,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
                        decoration: const InputDecoration(
                          labelText: 'Boat IP Address',
                          labelStyle: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _portController,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
                        decoration: const InputDecoration(
                          labelText: 'Port',
                          labelStyle: TextStyle(color: Color(0xFF8E959E), fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pskController,
                  obscureText: _obscurePsk,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    labelText: 'AES-256 Pre-Shared Key (32-bytes)',
                    labelStyle: const TextStyle(color: Color(0xFF8E959E), fontSize: 11),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePsk ? Icons.visibility_off : Icons.visibility,
                        color: const Color(0xFF8E959E),
                        size: 18,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePsk = !_obscurePsk;
                        });
                      },
                    ),
                  ),
                  onChanged: (val) => boat.setPreSharedKey(val),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Enable AES-256-CBC Encryption', style: TextStyle(color: Colors.white, fontSize: 12)),
                  subtitle: const Text('Matches <mbedtls/aes.h> on ESP32', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10)),
                  value: boat.isEncrypted,
                  activeColor: const Color(0xFF7FA688),
                  onChanged: (val) => boat.toggleEncryption(val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Offline UI Demo Mode Quick Toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF181C20),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: boat.isDemoMode ? const Color(0xFFBA68C8) : const Color(0xFF252B32),
              ),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: Icon(
                Icons.smart_toy_outlined,
                color: boat.isDemoMode ? const Color(0xFFBA68C8) : const Color(0xFF8E959E),
              ),
              title: const Text('Offline UI Demo Mode', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              subtitle: const Text('Local Dart GPS preview without hardware', style: TextStyle(color: Color(0xFF8E959E), fontSize: 10)),
              value: boat.isDemoMode,
              activeColor: const Color(0xFFBA68C8),
              onChanged: (val) => boat.toggleDemoMode(val),
            ),
          ),
          const SizedBox(height: 10),

          // 2-Click RTH Route Test Action
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withOpacity(0.06),
                side: BorderSide(color: Colors.white.withOpacity(0.18), width: 1.0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                showDialog(
                  context: context,
                  builder: (_) => const RthRouteTestDialog(),
                );
              },
              icon: const Icon(Icons.alt_route_rounded, size: 18, color: Color(0xFF7FA688)),
              label: const Text(
                'TEST RTH ROUTE (2-CLICK MAP)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Main Action Button (50px height)
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isConnected
                    ? const Color(0xFFD94444)
                    : (isConnecting ? const Color(0xFFE65100) : const Color(0xFF7FA688)),
                foregroundColor: isConnected || isConnecting ? Colors.white : const Color(0xFF101316),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 3,
              ),
              onPressed: () {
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
              icon: isConnecting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(isConnected ? Icons.link_off : Icons.link, size: 20),
              label: Text(
                isConnected
                    ? 'DISCONNECT FROM BOAT'
                    : (isConnecting ? 'CONNECTING...' : 'CONNECT TO BOAT'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
