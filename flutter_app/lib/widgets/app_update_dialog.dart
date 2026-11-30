import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_self_update_service.dart';
import '../services/github_release_service.dart';
import 'liquid_glass.dart';

/// Modal dialog that appears when a newer version of RivSweep GCS is released.
/// Presents update options in all available package formats:
/// 1. Android APK (1-click download & Package Installer trigger)
/// 2. Windows Portable ZIP (Standalone archive)
/// 3. Windows Runner EXE (Desktop runner executable)
/// 4. ESP32 Microcontroller OTA Binary (Firmware)
class AppUpdateDialog extends StatefulWidget {
  final GithubRelease release;

  const AppUpdateDialog({super.key, required this.release});

  static bool _alreadyCheckedThisSession = false;

  /// Shows the update modal dialog explicitly for a given release.
  static void showUpdateModal(BuildContext context, GithubRelease release) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => AppUpdateDialog(release: release),
    );
  }

  /// Checks GitHub Releases in the background and pops up the dialog if an update is found.
  static Future<void> checkAndShow(BuildContext context, {bool userTriggered = false}) async {
    if (!userTriggered && _alreadyCheckedThisSession) return;
    _alreadyCheckedThisSession = true;

    try {
      final releases = await GithubReleaseService.instance.fetchReleases(forceRefresh: true);
      if (releases.isEmpty) {
        if (userTriggered && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No releases found on GitHub.')),
          );
        }
        return;
      }

      final latest = releases.first;
      final bool isAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(latest);

      if (isAvail && context.mounted) {
        showDialog(
          context: context,
          barrierDismissible: true,
          builder: (_) => AppUpdateDialog(release: latest),
        );
      } else if (userTriggered && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'RivSweep GCS is up to date (Installed: v${AppSelfUpdateService.kAppInstalledVersion}).',
            ),
          ),
        );
      }
    } catch (e) {
      if (userTriggered && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Check for update failed: $e')),
        );
      }
    }
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String _statusText = '';
  String? _errorMessage;

  Future<void> _startSelfUpdate() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.05;
      _statusText = 'Starting download...';
      _errorMessage = null;
    });

    final success = await AppSelfUpdateService.instance.updateApp(
      release: widget.release,
      onProgress: (p, status) {
        if (mounted) {
          setState(() {
            _downloadProgress = p;
            _statusText = status;
          });
        }
      },
    );

    if (mounted) {
      setState(() {
        _isDownloading = false;
        if (!success) {
          _errorMessage = _statusText.isNotEmpty ? _statusText : 'Update failed.';
        }
      });
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final rel = widget.release;
    final apkAsset = rel.androidAppAsset;
    final winZipAsset = rel.windowsZipAsset;
    final winExeAsset = rel.windowsAppAsset;
    final otaAsset = rel.otaAsset;

    final isCurrentAndroid = !kIsWeb && Platform.isAndroid;
    final isCurrentWindows = !kIsWeb && Platform.isWindows;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        decoration: BoxDecoration(
          color: const Color(0xFF10151C),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.18), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF30D158).withOpacity(0.12),
              blurRadius: 32,
              offset: const Offset(0, 10),
            ),
            const BoxShadow(color: Colors.black87, blurRadius: 28, offset: Offset(0, 8)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Dialog Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF30D158).withOpacity(0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF30D158).withOpacity(0.4), width: 1.2),
                    ),
                    child: const Icon(
                      Icons.system_update_rounded,
                      color: Color(0xFF30D158),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'APP UPDATE AVAILABLE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'A new version of RivSweep GCS has been released on GitHub.',
                          style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white60),
                    onPressed: _isDownloading ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),

            // 2. Scrollable Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Version Comparison Strip
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.info_outline, size: 16, color: Colors.white70),
                              const SizedBox(width: 8),
                              Text(
                                'Installed: v${AppSelfUpdateService.kAppInstalledVersion}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                          const Icon(Icons.arrow_forward_rounded, size: 16, color: Color(0xFF30D158)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF30D158).withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF30D158), width: 1.0),
                            ),
                            child: Text(
                              'v${rel.cleanVersion} (LATEST)',
                              style: const TextStyle(
                                color: Color(0xFF30D158),
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Release Title & Changelog
                    if (rel.name.isNotEmpty) ...[
                      Text(
                        rel.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (rel.body.isNotEmpty) ...[
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 120),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.03),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: SingleChildScrollView(
                          child: Text(
                            rel.body,
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, height: 1.4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Available Formats Header
                    const Text(
                      'AVAILABLE PACKAGES & FORMATS:',
                      style: TextStyle(
                        color: Color(0xFF7FA688),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Format 1: Android APK
                    _buildFormatTile(
                      icon: Icons.android_rounded,
                      title: 'Android Phone & Tablet',
                      fileName: apkAsset?.name ?? 'RivSweep-GCS-Android.apk',
                      sizeText: _formatBytes(apkAsset?.size ?? 0),
                      desc: 'Full APK package with adaptive tablet HUD & touch joystick.',
                      url: apkAsset?.browserDownloadUrl,
                      isTargetPlatform: isCurrentAndroid,
                    ),
                    const SizedBox(height: 8),

                    // Format 2: Windows Portable ZIP
                    _buildFormatTile(
                      icon: Icons.folder_zip_rounded,
                      title: 'Windows Portable 64-bit',
                      fileName: winZipAsset?.name ?? 'RivSweep-GCS-Windows-Portable-x64.zip',
                      sizeText: _formatBytes(winZipAsset?.size ?? 0),
                      desc: 'Standalone ZIP archive. Extract anywhere and launch immediately.',
                      url: winZipAsset?.browserDownloadUrl,
                      isTargetPlatform: false,
                    ),
                    const SizedBox(height: 8),

                    // Format 3: Windows Runner EXE
                    _buildFormatTile(
                      icon: Icons.desktop_windows_rounded,
                      title: 'Windows Desktop Runner',
                      fileName: winExeAsset?.name ?? 'RivSweep-GCS-Windows.exe',
                      sizeText: _formatBytes(winExeAsset?.size ?? 0),
                      desc: 'Direct binary executable runner for Windows GCS.',
                      url: winExeAsset?.browserDownloadUrl,
                      isTargetPlatform: isCurrentWindows,
                    ),
                    const SizedBox(height: 8),

                    // Format 4: ESP32 Firmware
                    if (otaAsset != null) ...[
                      _buildFormatTile(
                        icon: Icons.memory_rounded,
                        title: 'ESP32 Microcontroller Firmware',
                        fileName: otaAsset.name,
                        sizeText: _formatBytes(otaAsset.size),
                        desc: 'Autonomous boat firmware for wireless over-the-air (OTA) updates.',
                        url: otaAsset.browserDownloadUrl,
                        isTargetPlatform: false,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // 3. Bottom Action Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Progress indicator if downloading
                  if (_isDownloading) ...[
                    Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _downloadProgress > 0 ? _downloadProgress : null,
                            minHeight: 6,
                            backgroundColor: Colors.white10,
                            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF30D158)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _statusText,
                          style: const TextStyle(color: Color(0xFF30D158), fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ],

                  if (_errorMessage != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 11),
                      ),
                    ),
                  ],

                  // 1-Click Update Button for current device
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF30D158),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      onPressed: _isDownloading ? null : _startSelfUpdate,
                      icon: const Icon(Icons.download_rounded, size: 20),
                      label: Text(
                        isCurrentAndroid
                            ? 'INSTALL UPDATE NOW (APK)'
                            : (isCurrentWindows ? 'UPDATE THIS PC NOW (EXE)' : 'UPDATE APP NOW'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Secondary Action Row: GitHub & Remind Later
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: () => _openUrl('https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white70),
                        label: const Text('View on GitHub', style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ),
                      TextButton(
                        onPressed: _isDownloading ? null : () => Navigator.of(context).pop(),
                        child: const Text('Remind Me Later', style: TextStyle(color: Color(0xFF8E959E), fontSize: 11)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatTile({
    required IconData icon,
    required String title,
    required String fileName,
    required String sizeText,
    required String desc,
    String? url,
    required bool isTargetPlatform,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isTargetPlatform ? const Color(0xFF30D158).withOpacity(0.08) : Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isTargetPlatform ? const Color(0xFF30D158).withOpacity(0.4) : Colors.white.withOpacity(0.08),
          width: 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: isTargetPlatform ? const Color(0xFF30D158) : Colors.white70),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isTargetPlatform ? const Color(0xFF30D158) : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                      ),
                    ),
                    if (sizeText.isNotEmpty)
                      Text(
                        sizeText,
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 10, fontFamily: 'monospace'),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  fileName,
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontFamily: 'monospace'),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                ),
              ],
            ),
          ),
          if (url != null && url.isNotEmpty) ...[
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.file_download_outlined, size: 18, color: Colors.white70),
              tooltip: 'Download $fileName',
              onPressed: () => _openUrl(url),
            ),
          ],
        ],
      ),
    );
  }
}
