import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_self_update_service.dart';
import '../services/board_detector_service.dart';
import '../services/github_release_service.dart';
import 'liquid_glass.dart';

/// Water-Droplet Apple Liquid Glass Modal presenting app updates in all formats:
/// Android APK, Windows Portable ZIP, Windows EXE, and ESP32 OTA Firmware.
class AppUpdateDialog extends StatefulWidget {
  final GithubRelease release;

  const AppUpdateDialog({super.key, required this.release});

  static bool _alreadyCheckedThisSession = false;

  static void showUpdateModal(BuildContext context, GithubRelease release) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss update modal',
      barrierColor: Colors.black.withOpacity(0.55),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) => Material(
        type: MaterialType.transparency,
        child: AppUpdateDialog(release: release),
      ),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  static Future<void> checkAndShow(BuildContext context, {bool userTriggered = false}) async {
    if (!userTriggered && _alreadyCheckedThisSession) return;
    _alreadyCheckedThisSession = true;

    try {
      final latest = await AppSelfUpdateService.instance.checkForUpdate(
        forceRefresh: true,
        respectDismissed: !userTriggered,
      );
      final installedVer = AppSelfUpdateService.instance.installedVersion;
      if (latest != null &&
          AppSelfUpdateService.compareSemVer(latest.cleanVersion, installedVer) > 0 &&
          context.mounted) {
        showUpdateModal(context, latest);
      } else if (userTriggered && context.mounted) {
        final releases = GithubReleaseService.instance.releases;
        if (releases.isEmpty) {
          LiquidGlassToast.show(context, 'No releases found on GitHub.');
        } else {
          LiquidGlassToast.show(
            context,
            'RivSweep GCS is up to date (Installed: v$installedVer).',
            icon: Icons.verified_rounded,
            accentColor: LiquidGlassTheme.accentRiverOlive,
          );
        }
      }
    } catch (e) {
      if (userTriggered && context.mounted) {
        LiquidGlassToast.show(
          context,
          'Check for update failed: $e',
          icon: Icons.error_outline,
          accentColor: LiquidGlassTheme.accentCoralDanger,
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
    final linuxAsset = rel.linuxAppAsset;
    final macAsset = rel.macosAppAsset;
    final webAsset = rel.webAppAsset;
    final activeChip = BoardDetectorService.instance.effectiveChipSlug;
    final otaAsset = rel.otaAssetForVariant(activeChip);

    final isCurrentAndroid = !kIsWeb && Platform.isAndroid;
    final isCurrentWindows = !kIsWeb && Platform.isWindows;
    final isCurrentLinux = !kIsWeb && Platform.isLinux;
    final isCurrentMacos = !kIsWeb && Platform.isMacOS;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
          child: LiquidGlassLens(
            variant: LiquidGlassVariant.frostedSheet,
            borderRadius: BorderRadius.circular(24),
            accentColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.55),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                  child: Row(
                    children: [
                      LiquidGlassLens(
                        variant: LiquidGlassVariant.crystalOrb,
                        width: 44,
                        height: 44,
                        borderRadius: BorderRadius.circular(14),
                        accentColor: LiquidGlassTheme.accentRiverOlive,
                        child: const Center(
                          child: Icon(Icons.system_update_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 22),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'APP UPDATE AVAILABLE',
                              style: LiquidGlassTheme.appTitle,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'A new version of RivSweep GCS has been released on GitHub.',
                              style: LiquidGlassTheme.body.copyWith(fontSize: 11),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      LiquidGlassOrb(
                        size: 36,
                        onTap: _isDownloading ? null : () => Navigator.of(context).pop(),
                        child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                      ),
                    ],
                  ),
                ),

                // 2. Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Version Strip (Responsive Wrap for narrow 390px Phones)
                        LiquidGlassLens(
                          variant: LiquidGlassVariant.recessedWell,
                          borderRadius: BorderRadius.circular(14),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, size: 15, color: Colors.white70),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Installed: v${AppSelfUpdateService.instance.installedVersion}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(Icons.arrow_forward_rounded, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: LiquidGlassTheme.accentRiverOlive, width: 1.0),
                                ),
                                child: Text(
                                  'v${rel.cleanVersion} (LATEST)',
                                  style: const TextStyle(
                                    color: LiquidGlassTheme.accentRiverOlive,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (rel.name.isNotEmpty) ...[
                          Text(rel.name, style: LiquidGlassTheme.cardTitle),
                          const SizedBox(height: 6),
                        ],
                        if (rel.body.isNotEmpty) ...[
                          LiquidGlassLens(
                            variant: LiquidGlassVariant.recessedWell,
                            borderRadius: BorderRadius.circular(12),
                            padding: const EdgeInsets.all(12),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 110),
                              child: SingleChildScrollView(
                                child: Text(
                                  rel.body,
                                  style: LiquidGlassTheme.body.copyWith(fontSize: 11),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        const Text('AVAILABLE PACKAGES & FORMATS:', style: LiquidGlassTheme.sectionHeader),
                        const SizedBox(height: 8),

                        _buildFormatTile(
                          icon: Icons.android_rounded,
                          title: 'Android Phone & Tablet',
                          fileName: apkAsset?.name ?? 'RivSweep-GCS-Android.apk',
                          sizeText: apkAsset != null && apkAsset.size > 0
                              ? _formatBytes(apkAsset.size)
                              : 'Release Page',
                          desc: apkAsset != null
                              ? 'Full APK package with adaptive tablet HUD & touch joystick.'
                              : 'Download Android APK from the GitHub Release page.',
                          url: apkAsset?.browserDownloadUrl ??
                              'https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}',
                          isTargetPlatform: isCurrentAndroid,
                        ),
                        const SizedBox(height: 8),
                        _buildFormatTile(
                          icon: Icons.folder_zip_rounded,
                          title: 'Windows Portable 64-bit',
                          fileName: winZipAsset?.name ?? 'RivSweep-GCS-Windows-Portable-x64.zip',
                          sizeText: _formatBytes(winZipAsset?.size ?? 0),
                          desc: 'Standalone ZIP archive. Extract anywhere and launch immediately.',
                          url: winZipAsset?.browserDownloadUrl ??
                              'https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}',
                          isTargetPlatform: false,
                        ),
                        const SizedBox(height: 8),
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
                        _buildFormatTile(
                          icon: Icons.terminal_rounded,
                          title: 'Linux Desktop (x64 GTK3)',
                          fileName: linuxAsset?.name ?? 'RivSweep-GCS-Linux-x64.tar.gz',
                          sizeText: linuxAsset != null && linuxAsset.size > 0
                              ? _formatBytes(linuxAsset.size)
                              : 'Release Page',
                          desc: 'Native 64-bit Linux bundle with Liquid Glass HUD & offline SQLite.',
                          url: linuxAsset?.browserDownloadUrl ??
                              'https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}',
                          isTargetPlatform: isCurrentLinux,
                        ),
                        const SizedBox(height: 8),
                        _buildFormatTile(
                          icon: Icons.laptop_mac_rounded,
                          title: 'macOS Desktop App',
                          fileName: macAsset?.name ?? 'RivSweep-GCS-macOS.zip',
                          sizeText: macAsset != null && macAsset.size > 0
                              ? _formatBytes(macAsset.size)
                              : 'Release Page',
                          desc: 'Native Apple macOS app bundle.',
                          url: macAsset?.browserDownloadUrl ??
                              'https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}',
                          isTargetPlatform: isCurrentMacos,
                        ),
                        if (webAsset != null) ...[
                          const SizedBox(height: 8),
                          _buildFormatTile(
                            icon: Icons.public_rounded,
                            title: 'Web PWA Bundle',
                            fileName: webAsset.name,
                            sizeText: _formatBytes(webAsset.size),
                            desc: 'Static Flutter Web build ready for Nginx / GitHub Pages hosting.',
                            url: webAsset.browserDownloadUrl,
                            isTargetPlatform: kIsWeb,
                          ),
                        ],
                        const SizedBox(height: 8),
                        if (otaAsset != null)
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
                    ),
                  ),
                ),

                // 3. Bottom Action Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isDownloading) ...[
                        LiquidGlassProgressBar(
                          value: _downloadProgress > 0 ? _downloadProgress : 0.2,
                          height: 6,
                          activeColor: LiquidGlassTheme.accentRiverOlive,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _statusText,
                          style: const TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (_errorMessage != null) ...[
                        LiquidGlassLens(
                          variant: LiquidGlassVariant.recessedWell,
                          borderRadius: BorderRadius.circular(10),
                          accentColor: LiquidGlassTheme.accentCoralDanger,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontSize: 11),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      LiquidGlassButton(
                        width: double.infinity,
                        height: 46,
                        borderRadius: BorderRadius.circular(14),
                        backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.26),
                        borderColor: LiquidGlassTheme.accentRiverOlive,
                        isDisabled: _isDownloading,
                        onTap: _startSelfUpdate,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.download_rounded, size: 18, color: LiquidGlassTheme.accentRiverOlive),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isCurrentAndroid
                                    ? '1-CLICK DOWNLOAD & INSTALL v${rel.cleanVersion}'
                                    : (isCurrentWindows
                                        ? 'UPDATE THIS PC NOW (v${rel.cleanVersion})'
                                        : 'UPDATE APP NOW (v${rel.cleanVersion})'),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      Row(
                        children: [
                          Expanded(
                            child: LiquidGlassButton(
                              borderRadius: BorderRadius.circular(10),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              onTap: () => _openUrl('https://github.com/KhanTafazzul/RivSweep/releases/tag/${rel.tagName}'),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.open_in_new_rounded, size: 13, color: Colors.white70),
                                  SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      'View on GitHub',
                                      style: TextStyle(color: Colors.white70, fontSize: 11),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: LiquidGlassButton(
                              borderRadius: BorderRadius.circular(10),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              isDisabled: _isDownloading,
                              onTap: () async {
                                await AppSelfUpdateService.instance.dismissAppUpdateVersion(
                                  rel.cleanVersion,
                                );
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                              child: const Center(
                                child: Text(
                                  'Later',
                                  style: TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
    required String? url,
    required bool isTargetPlatform,
  }) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(14),
      accentColor: isTargetPlatform ? LiquidGlassTheme.accentRiverOlive : null,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: isTargetPlatform ? LiquidGlassTheme.accentRiverOlive : Colors.white70),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: isTargetPlatform ? LiquidGlassTheme.accentRiverOlive : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 11.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (sizeText.isNotEmpty)
                      Text(
                        sizeText,
                        style: const TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 10, fontFamily: 'monospace'),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  fileName,
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontFamily: 'monospace'),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(color: LiquidGlassTheme.textMuted, fontSize: 10)),
              ],
            ),
          ),
          if (url != null && url.isNotEmpty) ...[
            const SizedBox(width: 8),
            LiquidGlassOrb(
              size: 34,
              tooltip: 'Download $fileName',
              onTap: () => _openUrl(url),
              child: const Icon(Icons.file_download_outlined, size: 16, color: Colors.white70),
            ),
          ],
        ],
      ),
    );
  }
}
