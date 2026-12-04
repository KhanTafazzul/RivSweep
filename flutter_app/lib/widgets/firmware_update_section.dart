import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../screens/esp_firmware_center_page.dart';
import '../services/app_self_update_service.dart';
import '../services/github_release_service.dart';
import '../services/wifi_ota_service.dart';
import 'app_update_dialog.dart';
import 'first_run_setup_dialog.dart';
import 'liquid_glass.dart';

/// 100% Water-Droplet Liquid Glass Firmware & App Update Panel.
class FirmwareAndAppUpdateSection extends StatefulWidget {
  const FirmwareAndAppUpdateSection({super.key});

  @override
  State<FirmwareAndAppUpdateSection> createState() => _FirmwareAndAppUpdateSectionState();
}

class _FirmwareAndAppUpdateSectionState extends State<FirmwareAndAppUpdateSection> {
  List<GithubRelease> _releases = [];
  bool _isLoading = false;

  bool _isUpdatingApp = false;
  double _appUpdateProgress = 0.0;
  String _appUpdateStatus = '';

  String? _flashingReleaseTag;
  WifiOtaProgress? _otaProgress;

  @override
  void initState() {
    super.initState();
    _loadReleases(forceRefresh: false);
  }

  Future<void> _loadReleases({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    try {
      final list = await GithubReleaseService.instance.fetchReleases(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _releases = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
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
        LiquidGlassToast.show(
          context,
          'App update failed: $_appUpdateStatus',
          icon: Icons.error_outline,
          accentColor: LiquidGlassTheme.accentCoralDanger,
        );
      }
    }
  }

  Future<void> _triggerWifiOta(GithubRelease release, BoatProvider boat, {required bool isRollback}) async {
    if (isRollback) {
      final currentVer = boat.telemetry.fwVer;
      final targetVer = release.cleanVersion;
      final confirm = await showLiquidGlassDialog<bool>(
        context: context,
        maxWidth: 440,
        accentColor: LiquidGlassTheme.accentAmberWarn,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.history_rounded, color: LiquidGlassTheme.accentAmberWarn, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Confirm Firmware Rollback', style: LiquidGlassTheme.cardTitle, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Roll back ESP32 wirelessly from v$currentVer to v$targetVer over Wi-Fi?\n\nDual-bank fail-safe partitions + 15s watchdog protect against bricking.',
              style: LiquidGlassTheme.body,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                LiquidGlassButton(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.pop(ctx, false),
                  child: const Text('CANCEL', style: LiquidGlassTheme.buttonLabel),
                ),
                const SizedBox(width: 8),
                LiquidGlassButton(
                  borderRadius: BorderRadius.circular(10),
                  backgroundColor: LiquidGlassTheme.accentAmberWarn.withOpacity(0.28),
                  borderColor: LiquidGlassTheme.accentAmberWarn,
                  onTap: () => Navigator.pop(ctx, true),
                  child: const Text('CONFIRM ROLLBACK', style: TextStyle(color: LiquidGlassTheme.accentAmberWarn, fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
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
        if (mounted) setState(() => _otaProgress = prog);
      },
    );

    if (mounted) {
      setState(() {
        _flashingReleaseTag = null;
        _otaProgress = null;
      });
      LiquidGlassToast.show(
        context,
        success
            ? 'Wireless firmware update to ${release.cleanVersion} succeeded!'
            : 'Wireless OTA update failed. Check Wi-Fi link.',
        icon: success ? Icons.check_circle : Icons.error_outline,
        accentColor: success ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCoralDanger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    final activeFw = boat.telemetry.fwVer.trim();
    final latestRelease = AppSelfUpdateService.instance.findLatestValidAppRelease(
          _releases,
          requirePlatformInstaller: true,
        ) ??
        (_releases.isNotEmpty ? _releases.first : null);
    final isAppUpdateAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(
      latestRelease,
      requirePlatformInstaller: true,
    );

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              LiquidGlassButton(
                borderRadius: BorderRadius.circular(10),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                isDisabled: _isLoading,
                onTap: () => _loadReleases(forceRefresh: true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoading)
                      const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: LiquidGlassTheme.accentRiverOlive))
                    else
                      const Icon(Icons.refresh, size: 13, color: LiquidGlassTheme.accentCyanNav),
                    const SizedBox(width: 4),
                    const Text('SYNC', style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // GCS App Card
          LiquidGlassLens(
            variant: LiquidGlassVariant.recessedWell,
            padding: const EdgeInsets.all(12),
            borderRadius: BorderRadius.circular(12),
            accentColor: isAppUpdateAvail ? LiquidGlassTheme.accentCyanNav : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.laptop_chromebook, size: 16, color: Colors.white70),
                          const SizedBox(width: 6),
                          const Text('RivSweep GCS', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'v${AppSelfUpdateService.instance.installedVersion}',
                              style: const TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 10.5, fontFeatures: [FontFeature.tabularFigures()]),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isAppUpdateAvail)
                      Text(
                        'v${latestRelease!.cleanVersion} READY',
                        style: const TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10, fontWeight: FontWeight.bold),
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
                        child: LiquidGlassButton(
                          height: 38,
                          onTap: _isUpdatingApp ? null : () => _startAppUpdate(latestRelease!),
                          borderRadius: BorderRadius.circular(10),
                          backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.25),
                          borderColor: LiquidGlassTheme.accentCyanNav,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.download_rounded, size: 15, color: Colors.white),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _isUpdatingApp ? _appUpdateStatus : 'UPDATE v${latestRelease!.cleanVersion}',
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LiquidGlassButton(
                        height: 38,
                        onTap: () => AppUpdateDialog.showUpdateModal(context, latestRelease!),
                        borderRadius: BorderRadius.circular(10),
                        borderColor: Colors.white24,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: const Text('ALL FORMATS', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  if (_isUpdatingApp) ...[
                    const SizedBox(height: 6),
                    LiquidGlassProgressBar(value: _appUpdateProgress, height: 5, activeColor: LiquidGlassTheme.accentCyanNav),
                  ],
                ] else if (latestRelease != null) ...[
                  const SizedBox(height: 8),
                  LiquidGlassButton(
                    borderRadius: BorderRadius.circular(10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    onTap: () => AppUpdateDialog.showUpdateModal(context, latestRelease),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.layers_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Packages in all formats (v${latestRelease.cleanVersion})',
                            style: const TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 10.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Connected ESP32 Firmware + Open Dedicated Firmware Center
          LiquidGlassLens(
            variant: LiquidGlassVariant.recessedWell,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                const Icon(Icons.memory, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('CONNECTED ESP32 FIRMWARE', style: TextStyle(color: Colors.white70, fontSize: 10), overflow: TextOverflow.ellipsis),
                      Text(
                        boat.hasLiveFeed ? 'v$activeFw (Active)' : 'Standby / Offline',
                        style: TextStyle(
                          color: boat.hasLiveFeed ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                LiquidGlassButton(
                  onTap: () => FirstRunSetupDialog.show(context),
                  borderRadius: BorderRadius.circular(8),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.usb, size: 13, color: Colors.white70),
                      SizedBox(width: 4),
                      Text('USB', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          LiquidGlassButton(
            width: double.infinity,
            height: 44,
            borderRadius: BorderRadius.circular(12),
            backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.20),
            borderColor: LiquidGlassTheme.accentRiverOlive,
            onTap: () => EspFirmwareCenterPage.open(context),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.developer_board_rounded, size: 16, color: LiquidGlassTheme.accentRiverOlive),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'OPEN FULL ESP32 FIRMWARE CENTER',
                    style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          if (_releases.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._releases.take(2).map((release) {
              final isCurrent = release.cleanVersion == activeFw;
              final isFlashingThis = _flashingReleaseTag == release.tagName;
              final dateStr = DateFormat('MMM d, yyyy').format(release.publishedAt);
              final isNewer = !isCurrent && release == _releases.first;
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  padding: const EdgeInsets.all(10),
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(release.tagName, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          Text(dateStr, style: const TextStyle(color: Colors.white54, fontSize: 10)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (isFlashingThis && _otaProgress != null)
                        LiquidGlassProgressBar(value: _otaProgress!.progress, height: 5, activeColor: LiquidGlassTheme.accentCyanNav)
                      else
                        LiquidGlassButton(
                          width: double.infinity,
                          height: 36,
                          borderRadius: BorderRadius.circular(9),
                          borderColor: isNewer ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentAmberWarn,
                          isDisabled: _flashingReleaseTag != null,
                          onTap: () => _triggerWifiOta(release, boat, isRollback: !isCurrent && !isNewer),
                          child: Text(
                            isCurrent ? 'REINSTALL VIA WI-FI' : (isNewer ? 'UPDATE VIA WI-FI' : 'ROLLBACK VIA WI-FI'),
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
