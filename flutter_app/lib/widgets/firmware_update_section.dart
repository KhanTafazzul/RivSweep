import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/app_self_update_service.dart';
import '../services/github_release_service.dart';
import '../services/wifi_ota_service.dart';
import 'app_update_dialog.dart';
import 'first_run_setup_dialog.dart';
import 'liquid_glass.dart';

class FirmwareAndAppUpdateSection extends StatefulWidget {
  const FirmwareAndAppUpdateSection({super.key});

  @override
  State<FirmwareAndAppUpdateSection> createState() => _FirmwareAndAppUpdateSectionState();
}

class _FirmwareAndAppUpdateSectionState extends State<FirmwareAndAppUpdateSection> {
  List<GithubRelease> _releases = [];
  bool _isLoading = false;

  // App Update State
  bool _isUpdatingApp = false;
  double _appUpdateProgress = 0.0;
  String _appUpdateStatus = '';

  // Wi-Fi OTA State
  String? _flashingReleaseTag;
  WifiOtaProgress? _otaProgress;

  @override
  void initState() {
    super.initState();
    _loadReleases(forceRefresh: false);
  }

  Future<void> _loadReleases({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
    });

    try {
      final list = await GithubReleaseService.instance.fetchReleases(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _releases = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _startAppUpdate(GithubRelease latestRelease) async {
    setState(() {
      _isUpdatingApp = true;
      _appUpdateProgress = 0.05;
      _appUpdateStatus = 'Starting app update...';
    });

    final success = await AppSelfUpdateService.instance.updateApp(
      release: latestRelease,
      onProgress: (prog, status) {
        if (mounted) {
          setState(() {
            _appUpdateProgress = prog;
            _appUpdateStatus = status;
          });
        }
      },
    );

    if (mounted) {
      setState(() => _isUpdatingApp = false);
      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('App update failed: $_appUpdateStatus')),
        );
      }
    }
  }

  Future<void> _triggerWifiOta(GithubRelease release, BoatProvider boat, {required bool isRollback}) async {
    if (isRollback) {
      final currentVer = boat.telemetry.fwVer;
      final targetVer = release.cleanVersion;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1B2228),
          title: const Row(
            children: [
              Icon(Icons.history_rounded, color: LiquidGlassTheme.accentAmberWarn, size: 22),
              SizedBox(width: 8),
              Text('Confirm Firmware Rollback', style: TextStyle(color: Colors.white, fontSize: 15)),
            ],
          ),
          content: Text(
            'Roll back ESP32 wirelessly from v$currentVer to v$targetVer over Wi-Fi?\n\nThis operation uses dual-bank fail-safe partitions and will not brick the boat.',
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: LiquidGlassTheme.accentAmberWarn),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('CONFIRM ROLLBACK', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() {
      _flashingReleaseTag = release.tagName;
      _otaProgress = const WifiOtaProgress(
        stage: WifiOtaStage.downloading,
        progress: 0.05,
        message: 'Preparing wireless OTA transfer...',
      );
    });

    final success = await WifiOtaService.instance.flashWirelessOta(
      release: release,
      boat: boat,
      onProgress: (prog) {
        if (mounted) {
          setState(() => _otaProgress = prog);
        }
      },
    );

    if (mounted) {
      setState(() {
        _flashingReleaseTag = null;
        _otaProgress = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: success ? const Color(0xFF1E3A24) : const Color(0xFF4A1818),
          content: Row(
            children: [
              Icon(success ? Icons.check_circle : Icons.error, color: success ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  success
                      ? 'Wireless firmware update to ${release.cleanVersion} succeeded!'
                      : 'Wireless OTA update failed. Check Wi-Fi link.',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final activeFw = boat.telemetry.fwVer.trim();
    final latestRelease = _releases.isNotEmpty ? _releases.first : null;
    final isAppUpdateAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(latestRelease);

    return LiquidGlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title & Refresh Action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.system_update_alt_rounded, color: LiquidGlassTheme.accentRiverOlive, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SOFTWARE & WIRELESS FIRMWARE',
                        style: LiquidGlassTheme.sectionHeader,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_isLoading)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: LiquidGlassTheme.accentRiverOlive))
              else
                InkWell(
                  onTap: () => _loadReleases(forceRefresh: true),
                  child: const Row(
                    children: [
                      Icon(Icons.refresh, size: 14, color: LiquidGlassTheme.accentCyanNav),
                      SizedBox(width: 4),
                      Text('SYNC RELEASES', style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // 1. Compact GCS App Card (Installed vs Latest)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isAppUpdateAvail ? LiquidGlassTheme.accentCyanNav.withOpacity(0.12) : Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isAppUpdateAvail ? LiquidGlassTheme.accentCyanNav : Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.laptop_chromebook, size: 16, color: Colors.white70),
                        const SizedBox(width: 6),
                        const Text('RivSweep GCS App', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Installed: v${AppSelfUpdateService.kAppInstalledVersion}',
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 10,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (isAppUpdateAvail)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: LiquidGlassTheme.accentCyanNav.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Update Available: v${latestRelease!.cleanVersion}',
                          style: const TextStyle(
                            color: LiquidGlassTheme.accentCyanNav,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      )
                    else
                      const Text('Up to date', style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 10.5, fontWeight: FontWeight.bold)),
                  ],
                ),
                if (isAppUpdateAvail) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: LiquidGlassButton(
                            onTap: _isUpdatingApp ? null : () => _startAppUpdate(latestRelease!),
                            borderRadius: BorderRadius.circular(10),
                            backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.25),
                            borderColor: LiquidGlassTheme.accentCyanNav,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (_isUpdatingApp)
                                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                else
                                  const Icon(Icons.download_rounded, size: 16, color: Colors.white),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _isUpdatingApp ? _appUpdateStatus : '1-CLICK UPDATE (v${latestRelease!.cleanVersion})',
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 40,
                        child: LiquidGlassButton(
                          onTap: () => AppUpdateDialog.showUpdateModal(context, latestRelease!),
                          borderRadius: BorderRadius.circular(10),
                          backgroundColor: Colors.white.withOpacity(0.06),
                          borderColor: Colors.white24,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.layers_outlined, size: 15, color: LiquidGlassTheme.accentCyanNav),
                              SizedBox(width: 6),
                              Text('ALL FORMATS', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_isUpdatingApp) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _appUpdateProgress,
                        minHeight: 5,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation<Color>(LiquidGlassTheme.accentCyanNav),
                      ),
                    ),
                  ],
                ] else if (latestRelease != null) ...[
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => AppUpdateDialog.showUpdateModal(context, latestRelease),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.layers_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                        const SizedBox(width: 4),
                        Text(
                          'Download packages in all formats for v${latestRelease.cleanVersion} (APK, ZIP, EXE, BIN)',
                          style: const TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // 2. Active Boat Firmware Status & Re-Open Wizard Button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.memory, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'CONNECTED ESP32 FIRMWARE',
                              style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 0.4),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 1),
                            Text(
                              boat.hasLiveFeed ? 'v$activeFw (Active on Boat)' : 'Awaiting Connection / Demo',
                              style: TextStyle(
                                color: boat.hasLiveFeed ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LiquidGlassButton(
                  onTap: () => FirstRunSetupDialog.show(context),
                  borderRadius: BorderRadius.circular(8),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  borderColor: Colors.white24,
                  child: const Row(
                    children: [
                      Icon(Icons.usb, size: 14, color: Colors.white70),
                      SizedBox(width: 5),
                      Text('USB WIZARD', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          const Divider(color: Colors.white10, height: 1),
          const SizedBox(height: 12),

          // 3. Firmware Version History List
          const Text('AVAILABLE FIRMWARE VERSIONS (WIRELESS WI-FI OTA)', style: LiquidGlassTheme.sectionHeader),
          const SizedBox(height: 4),
          const Text(
            'All updates and rollbacks stream wirelessly over Wi-Fi without any USB cable.',
            style: LiquidGlassTheme.body,
          ),
          const SizedBox(height: 10),

          if (_releases.isEmpty && !_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: Text('No release tags loaded yet.', style: TextStyle(color: Colors.white54, fontSize: 11))),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _releases.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final release = _releases[index];
                final isCurrent = release.cleanVersion == activeFw;
                final isFlashingThis = _flashingReleaseTag == release.tagName;
                final dateStr = DateFormat('MMM d, yyyy').format(release.publishedAt);

                // Determine if newer or older
                bool isNewer = false;
                if (!isCurrent) {
                  isNewer = index == 0; // release list is sorted newest first
                }

                return _buildVersionRow(
                  release: release,
                  isCurrent: isCurrent,
                  isNewer: isNewer,
                  isFlashingThis: isFlashingThis,
                  dateStr: dateStr,
                  boat: boat,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildVersionRow({
    required GithubRelease release,
    required bool isCurrent,
    required bool isNewer,
    required bool isFlashingThis,
    required String dateStr,
    required BoatProvider boat,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrent
            ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.08)
            : (isFlashingThis ? LiquidGlassTheme.accentCyanNav.withOpacity(0.12) : Colors.white.withOpacity(0.03)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCurrent
              ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.4)
              : (isFlashingThis ? LiquidGlassTheme.accentCyanNav : Colors.white10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    release.tagName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isCurrent)
                    _badge('INSTALLED (ACTIVE)', LiquidGlassTheme.accentRiverOlive)
                  else if (release.isLatest)
                    _badge('LATEST', LiquidGlassTheme.accentCyanNav)
                  else
                    _badge('OLDER VERSION', Colors.white38),
                ],
              ),
              Text(dateStr, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
            ],
          ),
          const SizedBox(height: 4),

          // Release Notes / Summary
          Text(
            release.body.trim().isNotEmpty
                ? release.body.split('\n').first.trim()
                : 'Dual-bank wireless OTA firmware binary.',
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

          const SizedBox(height: 10),

          // Action Button or Progress
          if (isFlashingThis && _otaProgress != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _otaProgress!.progress,
                minHeight: 6,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation<Color>(LiquidGlassTheme.accentCyanNav),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _otaProgress!.message,
                    style: const TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${(_otaProgress!.progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: LiquidGlassButton(
                      onTap: _flashingReleaseTag != null
                          ? null
                          : () => _triggerWifiOta(release, boat, isRollback: !isCurrent && !isNewer),
                      borderRadius: BorderRadius.circular(10),
                      backgroundColor: isCurrent
                          ? Colors.white.withOpacity(0.06)
                          : (isNewer
                              ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.2)
                              : LiquidGlassTheme.accentAmberWarn.withOpacity(0.18)),
                      borderColor: isCurrent
                          ? Colors.white24
                          : (isNewer ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentAmberWarn),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isCurrent
                                ? Icons.sync
                                : (isNewer ? Icons.wifi_protected_setup_rounded : Icons.history_rounded),
                            size: 15,
                            color: isCurrent
                                ? Colors.white70
                                : (isNewer ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentAmberWarn),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isCurrent
                                ? 'REINSTALL VIA WI-FI'
                                : (isNewer ? 'UPDATE VIA WI-FI' : 'INSTALL VIA WI-FI (ROLLBACK)'),
                            style: TextStyle(
                              color: isCurrent
                                  ? Colors.white70
                                  : (isNewer ? Colors.white : LiquidGlassTheme.accentAmberWarn),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _badge(String text, Color col) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: col.withOpacity(0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: col, width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: col,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
