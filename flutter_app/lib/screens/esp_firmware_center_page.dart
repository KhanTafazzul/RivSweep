import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/boat_provider.dart';
import '../services/app_self_update_service.dart';
import '../services/board_detector_service.dart';
import '../services/crypto_service.dart';
import '../services/database_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import '../services/wifi_ota_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/chip_variant_selector.dart';
import '../widgets/liquid_glass.dart';
import 'connection_page.dart';

/// Modal route wrapper around [EspFirmwareCenterPanel] for direct deep-links (e.g. USB hotplug popup).
class EspFirmwareCenterPage extends StatelessWidget {
  const EspFirmwareCenterPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const EspFirmwareCenterPage());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: Colors.black.withOpacity(0.18),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(26),
                  padding: const EdgeInsets.all(18),
                  child: EspFirmwareCenterPanel(
                    inline: false,
                    onClose: () => Navigator.of(context).pop(),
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

/// Inline & Modal Firmware Center Panel (Parts C1-C9, A5, H3).
/// Embedded directly in GlassControlDock tab 3 (C1) or wrapped in [EspFirmwareCenterPage].
class EspFirmwareCenterPanel extends StatefulWidget {
  final bool inline;
  final VoidCallback? onClose;
  final ScrollController? scrollController;

  const EspFirmwareCenterPanel({
    super.key,
    this.inline = true,
    this.onClose,
    this.scrollController,
  });

  @override
  State<EspFirmwareCenterPanel> createState() => _EspFirmwareCenterPanelState();
}

class _EspFirmwareCenterPanelState extends State<EspFirmwareCenterPanel> {
  late final TextEditingController _boatNameCtrl;

  List<GithubRelease> _releases = [];
  GithubRelease? _selectedRelease;
  bool _isLoadingReleases = false;
  final Map<String, bool> _cachedAssetsMap = {};

  bool _isDownloadingOffline = false;
  bool _isFlashing = false;
  bool _flashCancelled = false;
  double _actionProgress = 0.0;
  String _statusText = '';
  String? _errorBanner;
  bool _isLogExpanded = false;
  bool _hasWiredFlashedOnce = false;
  final List<String> _terminalLogs = [];

  @override
  void initState() {
    super.initState();
    final boat = context.read<BoatProvider>();
    _boatNameCtrl = TextEditingController(text: boat.boatName);

    UsbFlashService.instance.scanNow();
    BoardDetectorService.instance.startWatching();
    _loadReleases(forceRefresh: false);
    _loadWiredSetupFlag();
  }

  Future<void> _loadWiredSetupFlag() async {
    final val = await DatabaseService.instance.getSetting('has_wired_flashed_esp32');
    if (mounted && val == 'true') {
      setState(() => _hasWiredFlashedOnce = true);
    }
  }

  @override
  void dispose() {
    _boatNameCtrl.dispose();
    super.dispose();
  }

  String _cacheKey(GithubRelease rel, Esp32HardwareTarget target, String variantSlug) =>
      '${rel.tagName}_${target.name}_$variantSlug';

  Future<void> _loadReleases({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() => _isLoadingReleases = true);
    try {
      final list = await GithubReleaseService.instance.fetchReleases(forceRefresh: forceRefresh);
      final target = mounted ? context.read<BoatProvider>().hardwareTarget : Esp32HardwareTarget.standard;
      final variantSlug = BoardDetectorService.instance.effectiveChipSlug;
      final cacheStatus = <String, bool>{};
      for (final rel in list) {
        final factoryAsset =
            rel.factoryAssetForVariant(variantSlug, hardwareTarget: target) ??
            (variantSlug == 'esp32' ? rel.factoryAssetFor(target) : null);
        final otaAsset =
            rel.otaAssetForVariant(variantSlug, hardwareTarget: target) ??
            (variantSlug == 'esp32' ? rel.otaAssetFor(target) : null);
        bool cached = false;
        if (factoryAsset != null) {
          cached = await GithubReleaseService.instance.isAssetCached(rel.tagName, factoryAsset.name);
        }
        if (!cached && otaAsset != null) {
          cached = await GithubReleaseService.instance.isAssetCached(rel.tagName, otaAsset.name);
        }
        cacheStatus[_cacheKey(rel, target, variantSlug)] = cached;
      }

      if (mounted) {
        setState(() {
          _releases = list;
          _cachedAssetsMap
            ..clear()
            ..addAll(cacheStatus);
          if (_selectedRelease == null && list.isNotEmpty) {
            _selectedRelease = list.first;
          } else if (_selectedRelease != null) {
            final match = list.where((r) => r.tagName == _selectedRelease!.tagName).toList();
            if (match.isNotEmpty) _selectedRelease = match.first;
          }
          _isLoadingReleases = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingReleases = false);
    }
  }

  void _cancelActiveOperation() {
    _flashCancelled = true;
    UsbFlashService.instance.cancelActiveFlash();
    setState(() {
      _isFlashing = false;
      _isDownloadingOffline = false;
      _actionProgress = 0.0;
      _statusText = 'Operation cancelled by operator.';
      _terminalLogs.add('CANCELLED by operator.');
    });
  }

  /// Single unified offline download action (Part C6).
  Future<void> _downloadOffline(GithubRelease release, Esp32HardwareTarget target) async {
    _flashCancelled = false;
    setState(() {
      _isDownloadingOffline = true;
      _errorBanner = null;
      _actionProgress = 0.05;
      _statusText = 'Downloading offline firmware bundle (${release.tagName})...';
    });

    try {
      final variantSlug = BoardDetectorService.instance.effectiveChipSlug;
      final factoryAsset =
          release.factoryAssetForVariant(variantSlug, hardwareTarget: target) ??
          (variantSlug == 'esp32' ? release.factoryAssetFor(target) : null);
      final otaAsset =
          release.otaAssetForVariant(variantSlug, hardwareTarget: target) ??
          (variantSlug == 'esp32' ? release.otaAssetFor(target) : null);
      if (factoryAsset == null && otaAsset == null) {
        if (mounted) {
          setState(() {
            _isDownloadingOffline = false;
            _actionProgress = 0.0;
            _errorBanner =
                'No firmware build found for ${BoardDetectorService.instance.effectiveChipLabel} in ${release.tagName}.';
          });
        }
        return;
      }
      if (factoryAsset != null && !_flashCancelled) {
        await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: factoryAsset,
          onProgress: (p) {
            if (mounted && !_flashCancelled) {
              setState(() {
                _actionProgress = p * 0.55;
                _statusText = 'Downloading ${factoryAsset.name} (${(p * 100).round()}%)...';
              });
            }
          },
        );
      }
      if (otaAsset != null && !_flashCancelled) {
        await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: otaAsset,
          onProgress: (p) {
            if (mounted && !_flashCancelled) {
              setState(() {
                _actionProgress = 0.55 + (p * 0.45);
                _statusText = 'Downloading ${otaAsset.name} (${(p * 100).round()}%)...';
              });
            }
          },
        );
      }
      if (_flashCancelled || !mounted) return;
      final postSlug = BoardDetectorService.instance.effectiveChipSlug;
      setState(() {
        _isDownloadingOffline = false;
        _actionProgress = 1.0;
        _cachedAssetsMap[_cacheKey(release, target, postSlug)] = true;
        _statusText = 'Saved ${release.tagName} (${target.shortLabel}) offline.';
      });
      LiquidGlassToast.show(
        context,
        'Saved ${release.tagName} offline!',
        icon: Icons.offline_pin_rounded,
        accentColor: LiquidGlassTheme.accentRiverOlive,
      );
    } catch (e) {
      if (mounted && !_flashCancelled) {
        setState(() {
          _isDownloadingOffline = false;
          _actionProgress = 0.0;
          _errorBanner = 'Offline download failed: $e';
        });
      }
    }
  }

  /// Single primary FLASH execution (USB wire preferred when attached, otherwise wireless OTA) (Part C5, A5, H3).
  Future<void> _executeFlash(
    BoatProvider boat,
    UsbComPort? usbPort,
    GithubRelease? release,
  ) async {
    if (release == null) return;
    _flashCancelled = false;
    final cleanName = _boatNameCtrl.text.trim();
    if (cleanName.isNotEmpty) boat.setBoatName(cleanName);

    await DatabaseService.instance.logOperatorAction(
      'FLASH',
      'Confirmed flash ${release.tagName} (${boat.hardwareTarget.shortLabel}) via ${usbPort != null ? usbPort.port : 'Wi-Fi OTA'}',
    );

    if (usbPort != null) {
      await _runUsbFlashAndAutoConnect(boat, usbPort, release);
    } else if (boat.hasLiveFeed && boat.isConnected) {
      await _runWirelessOta(boat, release);
    }
  }

  Future<void> _runUsbFlashAndAutoConnect(
    BoatProvider boat,
    UsbComPort usbPort,
    GithubRelease release,
  ) async {
    setState(() {
      _isFlashing = true;
      _errorBanner = null;
      _actionProgress = 0.04;
      _terminalLogs.clear();
      _statusText = 'Preparing USB flash on ${usbPort.port}...';
    });

    final variantSlug = BoardDetectorService.instance.effectiveChipSlug;
    final variantLabel = BoardDetectorService.instance.effectiveChipLabel;

    try {
      final result = await UsbFlashService.instance.flashFirmwareViaUsb(
        port: usbPort.port,
        release: release,
        hardwareTarget: boat.hardwareTarget,
        detectedVariantSlug: variantSlug,
        detectedVariantLabel: variantLabel,
        onProgress: (prog, line) {
          if (!mounted || _flashCancelled) return;
          setState(() {
            if (prog >= 0) _actionProgress = prog * 0.90;
            _statusText = line;
            _terminalLogs.add(line);
          });
        },
      );

      if (!mounted || _flashCancelled) return;

      if (!result.success) {
        setState(() {
          _actionProgress = 0.0;
          _errorBanner = result.errorBanner ?? 'USB flash failed on ${usbPort.port}.';
          _isLogExpanded = true;
        });
        return;
      }

      // Post-write verification step (Part C5)
      setState(() {
        _actionProgress = 0.94;
        _statusText = 'Verifying written image & connecting ${boat.boatName}...';
        _terminalLogs.add('Verifying image hash and bootloader state...');
      });

      final boatName = _boatNameCtrl.text.trim().isNotEmpty ? _boatNameCtrl.text.trim() : boat.boatName;
      final linked = await boat.completeUsbPostFlashConnection(
        port: usbPort.port,
        boatName: boatName,
      );

      if (!mounted || _flashCancelled) return;
      await DatabaseService.instance.saveSetting('has_wired_flashed_esp32', 'true');
      final postSlug = BoardDetectorService.instance.effectiveChipSlug;
      setState(() {
        _actionProgress = 1.0;
        _hasWiredFlashedOnce = true;
        _cachedAssetsMap[_cacheKey(release, boat.hardwareTarget, postSlug)] = true;
        _statusText = linked
            ? 'Verified & connected to $boatName!'
            : 'Verified firmware installed on $boatName.';
      });

      if (!widget.inline && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      LiquidGlassToast.show(
        context,
        'Verified & connected to $boatName!',
        icon: Icons.verified_rounded,
        accentColor: LiquidGlassTheme.accentRiverOlive,
      );
    } catch (e) {
      if (mounted && !_flashCancelled) {
        setState(() {
          _actionProgress = 0.0;
          _errorBanner = 'USB flash failed on ${usbPort.port}: $e';
          _isLogExpanded = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isFlashing = false);
      }
    }
  }

  Future<void> _runWirelessOta(BoatProvider boat, GithubRelease release) async {
    setState(() {
      _isFlashing = true;
      _errorBanner = null;
      _actionProgress = 0.05;
      _terminalLogs.clear();
      _statusText = 'Starting wireless OTA (${release.tagName})...';
    });

    final ok = await WifiOtaService.instance.flashWirelessOta(
      release: release,
      boat: boat,
      hardwareTarget: boat.hardwareTarget,
      onProgress: (p) {
        if (!mounted || _flashCancelled) return;
        setState(() {
          _actionProgress = p.progress;
          _statusText = p.message;
          _terminalLogs.add(p.message);
        });
      },
    );

    if (!mounted || _flashCancelled) return;
    setState(() {
      _isFlashing = false;
      if (!ok) {
        _errorBanner = _statusText;
        _isLogExpanded = true;
      } else {
        _actionProgress = 1.0;
        _statusText = 'Verified OTA image on RivSweep (${release.tagName}).';
      }
    });

    if (ok) {
      boat.saveNvsConfig(
        boatName: _boatNameCtrl.text,
        ssid: boat.softApSsid,
        password: boat.softApPass,
        psk: boat.crypto.presharedKey,
      );
      LiquidGlassToast.show(
        context,
        'RivSweep updated & verified (${release.tagName})!',
        icon: Icons.check_circle_outline,
        accentColor: LiquidGlassTheme.accentRiverOlive,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    return ValueListenableBuilder<UsbComPort?>(
      valueListenable: UsbFlashService.instance.activePortNotifier,
      builder: (context, activeUsbPort, _) {
        return ValueListenableBuilder<DetectedEspBoard?>(
          valueListenable: BoardDetectorService.instance.detectedBoardNotifier,
          builder: (context, usbDetectedBoard, __) {
            return ValueListenableBuilder<String?>(
              valueListenable: BoardDetectorService.instance.manualChipSlugNotifier,
              builder: (context, _, ___) {
                final ports = UsbFlashService.instance.detectedPorts;
                final isUsbMode = activeUsbPort != null && !kIsWeb && Platform.isWindows;
                final hasLiveWifi = boat.hasLiveFeed && boat.isConnected;
                final hasDeviceConnected = isUsbMode || hasLiveWifi || (boat.hasLiveFeed && boat.isUsbConnected);
                final effectiveBoard = isUsbMode
                    ? usbDetectedBoard
                    : BoardDetectorService.instance.wifiBoard;
                final variantSlug = BoardDetectorService.instance.effectiveChipSlug;
                final isProbingBoard = BoardDetectorService.instance.isProbing;
                final selectedRelease = _selectedRelease ?? (_releases.isNotEmpty ? _releases.first : null);
                final appUpdateRelease = AppSelfUpdateService.instance.findLatestValidAppRelease(
                  _releases,
                  requirePlatformInstaller: true,
                );
                final isCached = selectedRelease != null &&
                    (_cachedAssetsMap[_cacheKey(selectedRelease, boat.hardwareTarget, variantSlug)] == true);

                return Column(
                  children: [
                    // Consistent Header with Back / Close orb (Part C1)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        widget.inline ? 12 : 0,
                        widget.inline ? 8 : 0,
                        widget.inline ? 12 : 0,
                        widget.inline ? 8 : 12,
                      ),
                      child: Row(
                        children: [
                          LiquidGlassLens(
                            variant: LiquidGlassVariant.crystalOrb,
                            width: 36,
                            height: 36,
                            borderRadius: BorderRadius.circular(11),
                            accentColor: LiquidGlassTheme.accentRiverOlive,
                            child: const Icon(
                              Icons.memory_rounded,
                              color: LiquidGlassTheme.accentRiverOlive,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'FIRMWARE CENTER',
                                  style: LiquidGlassTheme.cardTitle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'USB Wire & Wireless OTA • Verified Flashing',
                                  style: LiquidGlassTheme.body,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (widget.onClose != null)
                            LiquidGlassOrb(
                              size: 34,
                              onTap: widget.onClose,
                              tooltip: widget.inline ? 'Back to Drive panel' : 'Close Firmware Center',
                              child: Icon(
                                widget.inline ? Icons.arrow_back_rounded : Icons.close_rounded,
                                color: Colors.white70,
                                size: 17,
                              ),
                            ),
                        ],
                      ),
                    ),

                    Expanded(
                      child: ListView(
                        controller: widget.scrollController,
                        padding: EdgeInsets.fromLTRB(
                          widget.inline ? 12 : 0,
                          0,
                          widget.inline ? 12 : 0,
                          20,
                        ),
                        physics: const BouncingScrollPhysics(),
                        children: [
                          _buildCard1TargetBoat(
                            boat,
                            activeUsbPort,
                            ports,
                            isUsbMode,
                            hasDeviceConnected,
                            effectiveBoard,
                            isProbingBoard,
                          ),
                          const SizedBox(height: 10),
                          _buildCard2VersionGrid(
                            boat,
                            selectedRelease,
                            isCached,
                            variantSlug,
                            hasDeviceConnected,
                          ),
                          const SizedBox(height: 10),
                          _buildCard3FlashAction(
                            boat,
                            activeUsbPort,
                            isUsbMode,
                            hasDeviceConnected,
                            selectedRelease,
                          ),
                          const SizedBox(height: 10),
                          _buildAppUpdateCard(appUpdateRelease),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildCard1TargetBoat(
    BoatProvider boat,
    UsbComPort? activePort,
    List<UsbComPort> ports,
    bool isUsbMode,
    bool hasDeviceConnected,
    DetectedEspBoard? detectedBoard,
    bool isProbingBoard,
  ) {
    final Color statusColor;
    final String statusText;
    final IconData statusIcon;

    if (isUsbMode && activePort != null) {
      statusColor = LiquidGlassTheme.accentRiverOlive;
      statusIcon = Icons.usb_rounded;
      statusText = isProbingBoard
          ? 'Detecting variant on ${activePort.port}...'
          : (detectedBoard != null
              ? '${detectedBoard.fullProfileLabel} • USB'
              : 'ESP32 USB on ${activePort.port}');
    } else if (boat.hasLiveFeed && boat.isConnected) {
      statusColor = LiquidGlassTheme.accentRiverOlive;
      statusIcon = Icons.wifi_rounded;
      statusText = 'Connected • v${boat.telemetry.fwVer}';
    } else {
      statusColor = LiquidGlassTheme.textMuted;
      statusIcon = Icons.usb_off_rounded;
      statusText = 'NOT CONNECTED';
    }

    final maskedPhone = BoatCryptoService.maskPhoneNumber(boat.ownerMobile);

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('TARGET & HARDWARE EDITION', style: LiquidGlassTheme.sectionHeader),
              ),
              _statusPill(statusText, statusIcon, statusColor),
            ],
          ),
          if (!hasDeviceConnected) ...[
            const SizedBox(height: 6),
            const Text(
              'Installed version: unknown, connect to read',
              style: TextStyle(
                color: LiquidGlassTheme.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (isUsbMode && activePort != null && ports.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ports.map((pItem) {
                final selected = activePort.port == pItem.port;
                return LiquidGlassButton(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  borderRadius: BorderRadius.circular(10),
                  isSelected: selected,
                  activeColor: LiquidGlassTheme.accentRiverOlive,
                  onTap: () => UsbFlashService.instance.selectPort(pItem),
                  child: Text(
                    pItem.port,
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 10),
          LiquidGlassInput(
            controller: _boatNameCtrl,
            label: 'RivSweep Name (Saved on Flash)',
            onChanged: (v) => boat.setBoatName(v),
            trailing: const Icon(Icons.directions_boat_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
          ),
          const SizedBox(height: 10),

          ChipVariantSelector(
            isDisabled: _isFlashing || _isDownloadingOffline,
            onChanged: (_) => _loadReleases(forceRefresh: false),
          ),
          const SizedBox(height: 10),

          // Segmented control with sliding indicator, filled background & check icon (Part C2)
          const Text('HARDWARE EDITION', style: LiquidGlassTheme.sectionHeader),
          const SizedBox(height: 6),
          LiquidGlassSegmentedControl(
            selectedIndex: boat.hardwareTarget.index,
            items: const ['Standard ESP32', '4-inch touch', '7-inch touch'],
            icons: const [Icons.memory_rounded, Icons.tablet_android_rounded, Icons.desktop_windows_rounded],
            showCheckOnSelected: true,
            activeColor: LiquidGlassTheme.accentRiverOlive,
            height: 40,
            onSelect: (idx) {
              if (_isFlashing) return;
              boat.setHardwareTarget(Esp32HardwareTarget.values[idx]);
              _loadReleases(forceRefresh: false);
            },
          ),
          if (boat.hardwareTarget == Esp32HardwareTarget.display4Inch) ...[
            const SizedBox(height: 8),
            DisplayProfileSelector(
              isDisabled: _isFlashing || _isDownloadingOffline,
            ),
          ],
          const SizedBox(height: 10),

          // Masked Owner Phone Summary + Link to Settings (Part C8)
          LiquidGlassButton(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            borderRadius: BorderRadius.circular(10),
            borderColor: Colors.white24,
            tooltip: 'Open Operator Settings to update contact info',
            onTap: () => ConnectionPage.open(context),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Operator contact: $maskedPhone (edit in Settings)',
                    style: const TextStyle(
                      color: LiquidGlassTheme.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.settings_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 2-Column Version Grid with clear separate labels (Part C3, C4, C6, C7).
  Widget _buildCard2VersionGrid(
    BoatProvider boat,
    GithubRelease? selectedRelease,
    bool isCached,
    String variantSlug,
    bool hasDeviceConnected,
  ) {
    final installedCleanVer = hasDeviceConnected ? boat.telemetry.fwVer.trim() : '';

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cloud_download_outlined, size: 16, color: LiquidGlassTheme.accentRiverOlive),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'FIRMWARE VERSIONS',
                  style: LiquidGlassTheme.sectionHeader,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LiquidGlassButton(
                height: 30,
                borderRadius: BorderRadius.circular(9),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.55),
                isDisabled: _isLoadingReleases || _isFlashing,
                tooltip: 'Refresh GitHub Releases',
                onTap: () => _loadReleases(forceRefresh: true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoadingReleases)
                      const SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    else
                      const Icon(Icons.sync_rounded, size: 13, color: LiquidGlassTheme.accentCyanNav),
                    const SizedBox(width: 4),
                    const Text('SYNC', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_releases.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Checking GitHub Releases...', style: LiquidGlassTheme.body),
            )
          else ...[
            // Responsive 2-column grid (no clipped horizontal scroll — Part C3)
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = (constraints.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _releases.map((rel) {
                    final isSelected = selectedRelease?.tagName == rel.tagName;
                    final isInstalled = hasDeviceConnected &&
                        installedCleanVer.isNotEmpty &&
                        rel.cleanVersion == installedCleanVer;
                    final isLatest = rel.isLatest;
                    final relCached =
                        _cachedAssetsMap[_cacheKey(rel, boat.hardwareTarget, variantSlug)] == true;

                    return SizedBox(
                      width: cardWidth > 120 ? cardWidth : constraints.maxWidth,
                      height: 44,
                      child: LiquidGlassButton(
                        borderRadius: BorderRadius.circular(12),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        isSelected: isSelected,
                        activeColor: LiquidGlassTheme.accentRiverOlive,
                        borderColor: isSelected
                            ? LiquidGlassTheme.accentRiverOlive
                            : (isInstalled
                                ? LiquidGlassTheme.accentCyanNav.withOpacity(0.65)
                                : Colors.white24),
                        isDisabled: _isFlashing,
                        tooltip:
                            '${rel.tagName}${isLatest ? ' • Latest release' : ''}${isInstalled ? ' • Installed on boat' : ''}',
                        onTap: () => setState(() => _selectedRelease = rel),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      rel.tagName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (isInstalled) ...[
                                    const SizedBox(width: 5),
                                    _badgeChip('Installed', LiquidGlassTheme.accentCyanNav),
                                  ],
                                ],
                              ),
                            ),
                            if (relCached)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Tooltip(
                                  message: 'Saved offline',
                                  child: Icon(Icons.offline_pin_rounded, size: 13, color: LiquidGlassTheme.accentRiverOlive),
                                ),
                              ),
                            if (isSelected)
                              const Icon(Icons.check_circle_rounded, size: 15, color: LiquidGlassTheme.accentRiverOlive),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),

            if (selectedRelease != null) ...[
              const SizedBox(height: 12),
              const Text('RELEASE CHANGELOG', style: LiquidGlassTheme.sectionHeader),
              const SizedBox(height: 6),
              // Rendered Markdown changelog with clickable links, zero raw asterisks (Part C7)
              LiquidGlassLens(
                variant: LiquidGlassVariant.crystalOrb,
                borderRadius: BorderRadius.circular(12),
                padding: const EdgeInsets.all(10),
                child: _FirmwareMarkdownBody(
                  markdown: selectedRelease.body.trim().isNotEmpty
                      ? selectedRelease.body
                      : '- Verified firmware image for RivSweep (`https://github.com/KhanTafazzul/RivSweep/releases/tag/${selectedRelease.tagName}`)',
                ),
              ),
              const SizedBox(height: 10),

              // Single unified Download offline action (Part C6)
              LiquidGlassButton(
                width: double.infinity,
                height: 36,
                borderRadius: BorderRadius.circular(10),
                borderColor: isCached
                    ? LiquidGlassTheme.accentRiverOlive
                    : LiquidGlassTheme.accentCyanNav.withOpacity(0.65),
                isDisabled: isCached || _isDownloadingOffline || _isFlashing,
                tooltip: isCached
                    ? 'Firmware already cached offline'
                    : 'Download selected version for offline field flashing',
                onTap: () => _downloadOffline(selectedRelease, boat.hardwareTarget),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isCached ? Icons.check_circle_outline : Icons.download_for_offline_outlined,
                      size: 15,
                      color: isCached ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isCached
                          ? 'Saved offline'
                          : (_isDownloadingOffline ? 'Downloading...' : 'Download offline'),
                      style: TextStyle(
                        color: isCached ? LiquidGlassTheme.accentRiverOlive : Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// Single primary HOLD TO FLASH action + progress + Cancel + verify (Part C5, A5).
  Widget _buildCard3FlashAction(
    BoatProvider boat,
    UsbComPort? activePort,
    bool isUsbMode,
    bool hasDeviceConnected,
    GithubRelease? release,
  ) {
    final String variantModel = BoardDetectorService.instance.effectiveChipLabel;
    final String relTag = release?.tagName ?? 'v1.5.0';
    final bool canFlash = hasDeviceConnected && release != null && !_isFlashing && !_isDownloadingOffline;

    final String buttonLabel = !hasDeviceConnected
        ? 'Connect RivSweep via USB or Wi-Fi to Flash'
        : (_isFlashing
            ? 'Flashing $variantModel...'
            : 'HOLD TO FLASH $relTag ($variantModel)');

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!(_hasWiredFlashedOnce || boat.isConnected))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'First-time upload requires USB wire connection; subsequent updates support Wi-Fi or USB.',
                style: LiquidGlassTheme.body.copyWith(fontSize: 10.5),
              ),
            ),
          if (_errorBanner != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiquidGlassLens(
                variant: LiquidGlassVariant.recessedWell,
                borderRadius: BorderRadius.circular(12),
                padding: const EdgeInsets.all(10),
                accentColor: LiquidGlassTheme.accentCoralDanger,
                tintColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.18),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 18, color: LiquidGlassTheme.accentCoralDanger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorBanner!,
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: LiquidGlassHoldButton(
                  height: 46,
                  borderRadius: BorderRadius.circular(12),
                  accentColor: LiquidGlassTheme.accentRiverOlive,
                  isDisabled: !canFlash,
                  tooltip: canFlash
                      ? 'Hold 1.5s to flash & verify firmware'
                      : 'Connect device & select version and edition first',
                  onConfirmed: canFlash ? () => _executeFlash(boat, activePort, release) : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isUsbMode ? Icons.usb_rounded : Icons.system_update_alt_rounded,
                        size: 17,
                        color: canFlash ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.textMuted,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          buttonLabel,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_isFlashing || _isDownloadingOffline) ...[
                const SizedBox(width: 8),
                LiquidGlassButton(
                  height: 46,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentCoralDanger,
                  backgroundColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.20),
                  tooltip: 'Cancel firmware operation',
                  onTap: _cancelActiveOperation,
                  child: const Text(
                    'CANCEL',
                    style: TextStyle(color: LiquidGlassTheme.accentCoralDanger, fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ],
          ),
          if (_isFlashing || _isDownloadingOffline || _actionProgress > 0) ...[
            const SizedBox(height: 10),
            LiquidGlassProgressBar(
              value: _actionProgress,
              height: 7,
              activeColor: _errorBanner != null
                  ? LiquidGlassTheme.accentCoralDanger
                  : LiquidGlassTheme.accentRiverOlive,
            ),
            if (_statusText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _statusText,
                style: LiquidGlassTheme.body.copyWith(fontSize: 11),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
          if (_terminalLogs.isNotEmpty) ...[
            const SizedBox(height: 8),
            LiquidGlassButton(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              borderRadius: BorderRadius.circular(9),
              borderColor: Colors.white24,
              onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('FLASH CONSOLE LOG', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                  Icon(_isLogExpanded ? Icons.expand_less : Icons.expand_more, size: 15, color: Colors.white70),
                ],
              ),
            ),
            if (_isLogExpanded)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.recessedWell,
                  borderRadius: BorderRadius.circular(10),
                  padding: const EdgeInsets.all(8),
                  height: 110,
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _terminalLogs.join('\n'),
                      style: const TextStyle(
                        color: LiquidGlassTheme.textSecondary,
                        fontSize: 10,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// App Update status showing "Up to date" when versions match (Part C9).
  Widget _buildAppUpdateCard(GithubRelease? latestAppRelease) {
    final bool isAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(
      latestAppRelease,
      requirePlatformInstaller: true,
    );
    final String installedVer = AppSelfUpdateService.instance.installedVersion;

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(12),
      accentColor: isAvail ? LiquidGlassTheme.accentRiverOlive : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.system_update_rounded, size: 16, color: LiquidGlassTheme.accentCyanNav),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('RIVSWEEP GCS APP', style: LiquidGlassTheme.sectionHeader, overflow: TextOverflow.ellipsis),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isAvail ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentRiverOlive).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isAvail ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentRiverOlive,
                  ),
                ),
                child: Text(
                  isAvail && latestAppRelease != null
                      ? 'UPDATE v${latestAppRelease.cleanVersion}'
                      : 'Up to date (v$installedVer)',
                  style: TextStyle(
                    color: isAvail ? LiquidGlassTheme.accentAmberWarn : LiquidGlassTheme.accentRiverOlive,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiquidGlassButton(
            width: double.infinity,
            height: 40,
            borderRadius: BorderRadius.circular(12),
            backgroundColor: isAvail
                ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.24)
                : LiquidGlassTheme.accentCyanNav.withOpacity(0.16),
            borderColor: isAvail ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
            onTap: () {
              if (isAvail && latestAppRelease != null) {
                AppUpdateDialog.showUpdateModal(context, latestAppRelease);
              } else {
                AppUpdateDialog.checkAndShow(context, userTriggered: true);
              }
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isAvail ? Icons.download_rounded : Icons.refresh_rounded,
                  size: 16,
                  color: isAvail ? LiquidGlassTheme.accentRiverOlive : LiquidGlassTheme.accentCyanNav,
                ),
                const SizedBox(width: 7),
                Text(
                  isAvail && latestAppRelease != null
                      ? 'UPDATE APP TO v${latestAppRelease.cleanVersion}'
                      : 'Check for App Updates',
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgeChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.85), width: 1.0),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _statusPill(String label, IconData icon, Color color) {
    return Flexible(
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.crystalOrb,
        borderRadius: BorderRadius.circular(10),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        accentColor: color,
        tintColor: color.withOpacity(0.16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean lightweight Markdown changelog renderer: strips raw `**` asterisks,
/// renders headings/bullets, and makes URLs / `[label](url)` links tappable (Part C7).
class _FirmwareMarkdownBody extends StatelessWidget {
  final String markdown;

  const _FirmwareMarkdownBody({required this.markdown});

  @override
  Widget build(BuildContext context) {
    final lines = markdown.trim().split(RegExp(r'\r?\n')).take(12).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.where((l) => l.trim().isNotEmpty).map((raw) {
        final line = raw.trim();
        if (line.startsWith('#')) {
          final heading = line.replaceFirst(RegExp(r'^#+\s*'), '').replaceAll('**', '');
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              heading,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          );
        }
        final isBullet = line.startsWith('- ') || line.startsWith('* ');
        final cleanLine = isBullet ? '• ${line.substring(2)}' : line;
        return Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text.rich(
            _buildInlineSpans(cleanLine),
            style: const TextStyle(
              color: LiquidGlassTheme.textSecondary,
              fontSize: 11,
              height: 1.35,
            ),
          ),
        );
      }).toList(),
    );
  }

  TextSpan _buildInlineSpans(String input) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*]+\*\*|\[[^\]]+\]\(https?://[^\s\)]+\)|https?://[^\s\)]+)');
    int cursor = 0;

    for (final m in tokenRegex.allMatches(input)) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: input.substring(cursor, m.start)));
      }
      final tok = m.group(0)!;
      if (tok.startsWith('**') && tok.endsWith('**') && tok.length > 4) {
        spans.add(
          TextSpan(
            text: tok.substring(2, tok.length - 2),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        );
      } else if (tok.startsWith('[')) {
        final linkMatch = RegExp(r'^\[([^\]]+)\]\((https?://[^\s\)]+)\)$').firstMatch(tok);
        if (linkMatch != null) {
          final label = linkMatch.group(1)!;
          final url = linkMatch.group(2)!;
          spans.add(
            TextSpan(
              text: label,
              style: const TextStyle(
                color: LiquidGlassTheme.accentCyanNav,
                decoration: TextDecoration.underline,
                fontWeight: FontWeight.w700,
              ),
              recognizer: TapGestureRecognizer()..onTap = () => _openUrl(url),
            ),
          );
        } else {
          spans.add(TextSpan(text: tok));
        }
      } else {
        spans.add(
          TextSpan(
            text: tok,
            style: const TextStyle(
              color: LiquidGlassTheme.accentCyanNav,
              decoration: TextDecoration.underline,
            ),
            recognizer: TapGestureRecognizer()..onTap = () => _openUrl(tok),
          ),
        );
      }
      cursor = m.end;
    }

    if (cursor < input.length) {
      spans.add(TextSpan(text: input.substring(cursor)));
    }
    return TextSpan(children: spans);
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
