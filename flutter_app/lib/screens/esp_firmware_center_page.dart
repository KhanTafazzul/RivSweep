import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/boat_provider.dart';
import '../services/app_self_update_service.dart';
import '../services/board_detector_service.dart';
import '../services/database_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import '../services/wifi_ota_service.dart';
import '../theme/rivsweep_theme.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/chip_variant_selector.dart';
import '../widgets/liquid_glass.dart';

/// Modal route wrapper around [EspFirmwareCenterPanel] for direct deep-links.
class EspFirmwareCenterPage extends StatelessWidget {
  const EspFirmwareCenterPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const EspFirmwareCenterPage());
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: p.canvasBg.withOpacity(0.28),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LiquidGlassLens(
                  variant: LiquidGlassVariant.frostedSheet,
                  borderRadius: BorderRadius.circular(24),
                  padding: const EdgeInsets.all(16),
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

/// Inline & Modal Firmware Center Panel (Parts C1-C9, F1-F8, R1, M9, A5, H3).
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

  Future<void> _downloadOffline(GithubRelease release, Esp32HardwareTarget target) async {
    final p = RivSweepTheme.of(context);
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
          onProgress: (prog) {
            if (mounted && !_flashCancelled) {
              setState(() {
                _actionProgress = prog * 0.55;
                _statusText = 'Downloading ${factoryAsset.name} (${(prog * 100).round()}%)...';
              });
            }
          },
        );
      }
      if (otaAsset != null && !_flashCancelled) {
        await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: otaAsset,
          onProgress: (prog) {
            if (mounted && !_flashCancelled) {
              setState(() {
                _actionProgress = 0.55 + (prog * 0.45);
                _statusText = 'Downloading ${otaAsset.name} (${(prog * 100).round()}%)...';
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
        'Saved ${release.tagName} for offline use',
        icon: Icons.cloud_done_outlined,
        accentColor: p.safeGreen,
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
    final p = RivSweepTheme.of(context);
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

      setState(() {
        _actionProgress = 0.94;
        _statusText = 'Verifying written image and connecting ${boat.boatName}...';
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
            ? 'Verified and connected to $boatName'
            : 'Verified firmware installed on $boatName';
      });

      if (!widget.inline && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      LiquidGlassToast.show(
        context,
        'Verified and connected to $boatName',
        icon: Icons.verified_rounded,
        accentColor: p.safeGreen,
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
    final p = RivSweepTheme.of(context);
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
      onProgress: (prog) {
        if (!mounted || _flashCancelled) return;
        setState(() {
          _actionProgress = prog.progress;
          _statusText = prog.message;
          _terminalLogs.add(prog.message);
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
        'RivSweep updated (${release.tagName})',
        icon: Icons.check_circle_outline,
        accentColor: p.safeGreen,
      );
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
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
                    // Consistent panel header with Back / Close orb (Part C1)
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
                            width: 40,
                            height: 40,
                            borderRadius: BorderRadius.circular(12),
                            accentColor: p.infoBlue,
                            child: Icon(
                              Icons.memory_rounded,
                              color: p.infoBlueText,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Firmware center',
                                  style: p.titleScreen.copyWith(fontSize: 18),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'USB wire and wireless OTA flashing',
                                  style: p.secondary,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (widget.onClose != null)
                            LiquidGlassOrb(
                              size: 40,
                              onTap: widget.onClose,
                              tooltip: widget.inline ? 'Back to Drive panel' : 'Close Firmware center',
                              child: Icon(
                                widget.inline ? Icons.arrow_back_rounded : Icons.close_rounded,
                                color: p.textSecondary,
                                size: 18,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Scrollable cards above sticky Flash bar (F6)
                    Expanded(
                      child: ListView(
                        controller: widget.scrollController,
                        padding: EdgeInsets.fromLTRB(
                          widget.inline ? 12 : 0,
                          0,
                          widget.inline ? 12 : 0,
                          14,
                        ),
                        physics: const BouncingScrollPhysics(),
                        children: [
                          _buildCard1Target(
                            p: p,
                            boat: boat,
                            activePort: activeUsbPort,
                            ports: ports,
                            isUsbMode: isUsbMode,
                            hasDeviceConnected: hasDeviceConnected,
                            detectedBoard: effectiveBoard,
                            isProbingBoard: isProbingBoard,
                          ),
                          const SizedBox(height: 12),
                          _buildCard2VersionGrid(
                            p: p,
                            boat: boat,
                            selectedRelease: selectedRelease,
                            variantSlug: variantSlug,
                          ),
                          const SizedBox(height: 12),
                          _buildCard3DownloadsGroup(
                            p: p,
                            boat: boat,
                            selectedRelease: selectedRelease,
                            isCached: isCached,
                            latestAppRelease: appUpdateRelease,
                          ),
                        ],
                      ),
                    ),

                    // F6 Sticky bottom Flash bar
                    _buildStickyFlashBar(
                      p: p,
                      boat: boat,
                      activePort: activeUsbPort,
                      isUsbMode: isUsbMode,
                      hasDeviceConnected: hasDeviceConnected,
                      release: selectedRelease,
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

  /// Target card: F2 heading "TARGET", Hardware edition on its own row, F3 green edition only,
  /// F1 "Unknown" until live boat read, R1 "Boat name" label, M9 no operator contact copy.
  Widget _buildCard1Target({
    required RivSweepPalette p,
    required BoatProvider boat,
    required UsbComPort? activePort,
    required List<UsbComPort> ports,
    required bool isUsbMode,
    required bool hasDeviceConnected,
    required DetectedEspBoard? detectedBoard,
    required bool isProbingBoard,
  }) {
    final RivSemanticTone tone;
    final String statusText;
    final IconData statusIcon;

    if (isUsbMode && activePort != null) {
      tone = RivSemanticTone.safeGreen;
      statusIcon = Icons.usb_rounded;
      statusText = isProbingBoard
          ? 'Detecting variant on ${activePort.port}...'
          : (detectedBoard != null
              ? '${detectedBoard.fullProfileLabel} • USB'
              : 'ESP32 USB on ${activePort.port}');
    } else if (boat.hasLiveFeed && boat.isConnected) {
      tone = RivSemanticTone.safeGreen;
      statusIcon = Icons.wifi_rounded;
      statusText = boat.installedFirmwareVersion != null
          ? 'Connected • v${boat.installedFirmwareVersion}'
          : 'Connected';
    } else {
      tone = RivSemanticTone.neutralGrey;
      statusIcon = Icons.usb_off_rounded;
      statusText = 'Not connected';
    }

    final installedDisplay = boat.installedFirmwareVersion != null
        ? 'Installed on boat: v${boat.installedFirmwareVersion}'
        : 'Installed version: Unknown — connect to read';

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // F2: Shortened heading "TARGET"
              Expanded(child: Text('TARGET', style: p.sectionLabel)),
              _statusPill(p, statusText, statusIcon, tone),
            ],
          ),
          const SizedBox(height: 6),
          // F1: Show installed only after live read, otherwise Unknown
          Text(
            installedDisplay,
            style: p.secondary.copyWith(
              color: boat.installedFirmwareVersion != null ? p.safeGreenText : p.neutralGreyText,
            ),
          ),

          if (isUsbMode && activePort != null && ports.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ports.map((pItem) {
                final selected = activePort.port == pItem.port;
                return LiquidGlassButton(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  borderRadius: BorderRadius.circular(10),
                  isSelected: selected,
                  activeColor: p.infoBlue,
                  onTap: () => UsbFlashService.instance.selectPort(pItem),
                  child: Text(
                    pItem.port,
                    style: p.pill.copyWith(color: selected ? p.textPrimary : p.textSecondary),
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 12),
          // R1: Consistent Boat name label
          LiquidGlassInput(
            controller: _boatNameCtrl,
            label: 'Boat name',
            maxLength: 24,
            helperText: 'Saved to the boat\'s memory. Applies after you connect.',
            isDisabled: _isFlashing,
            onChanged: (val) => boat.setBoatName(val),
            trailing: Icon(Icons.directions_boat_outlined, size: 17, color: p.infoBlueText),
          ),
          const SizedBox(height: 12),

          // F2: Hardware edition label on its own row; F3: Green only for selected hardware edition
          Text('Hardware edition', style: p.secondary),
          const SizedBox(height: 6),
          LiquidGlassSegmentedControl(
            items: Esp32HardwareTarget.values.map((e) => e.shortLabel).toList(),
            selectedIndex: boat.hardwareTarget.index,
            activeColor: p.safeGreen,
            showCheckOnSelected: true,
            isDisabled: _isFlashing,
            onSelect: (idx) {
              boat.setHardwareTarget(Esp32HardwareTarget.values[idx]);
              _loadReleases(forceRefresh: false);
            },
          ),
          const SizedBox(height: 10),

          // F3: Chip Variant uses neutral styling
          ChipVariantSelector(
            isDisabled: _isFlashing,
            compact: true,
            onChanged: (_) => _loadReleases(forceRefresh: false),
          ),
          if (boat.hardwareTarget == Esp32HardwareTarget.display4Inch) ...[
            const SizedBox(height: 8),
            DisplayProfileSelector(isDisabled: _isFlashing, compact: true),
          ],
        ],
      ),
    );
  }

  /// Firmware Version Grid (F1, F3, F4, F7)
  Widget _buildCard2VersionGrid({
    required RivSweepPalette p,
    required BoatProvider boat,
    required GithubRelease? selectedRelease,
    required String variantSlug,
  }) {
    final installedCleanVer = boat.installedFirmwareVersion ?? '';

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_download_outlined, size: 17, color: p.infoBlueText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'FIRMWARE VERSION',
                  style: p.sectionLabel,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LiquidGlassButton(
                height: 34,
                borderRadius: BorderRadius.circular(9),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                borderColor: p.rimLightEdge,
                isDisabled: _isLoadingReleases || _isFlashing,
                tooltip: 'Refresh GitHub Releases',
                onTap: () => _loadReleases(forceRefresh: true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoadingReleases)
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2, color: p.textPrimary),
                      )
                    else
                      Icon(Icons.sync_rounded, size: 15, color: p.infoBlueText),
                    const SizedBox(width: 6),
                    Text('Sync', style: p.pill.copyWith(color: p.textPrimary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // F1: Single legend above the version grid with two distinct icons
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_done_outlined, size: 15, color: p.infoBlueText),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Downloaded for offline use',
                      style: p.secondary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.memory_rounded, size: 15, color: p.safeGreenText),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Installed on boat',
                      style: p.secondary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_releases.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Checking GitHub Releases...', style: p.body),
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = (constraints.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _releases.map((rel) {
                    final isSelected = selectedRelease?.tagName == rel.tagName;
                    // F1: Installed indicator ONLY appears after a live firmware read
                    final isInstalled = boat.hasLiveFirmwareRead &&
                        installedCleanVer.isNotEmpty &&
                        rel.cleanVersion == installedCleanVer;
                    final relCached =
                        _cachedAssetsMap[_cacheKey(rel, boat.hardwareTarget, variantSlug)] == true;

                    // F3: Blue for selected version; Green chip icon for installed
                    return SizedBox(
                      width: cardWidth > 140 ? cardWidth : constraints.maxWidth,
                      height: 48,
                      child: LiquidGlassButton(
                        borderRadius: BorderRadius.circular(12),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        isSelected: isSelected,
                        activeColor: p.infoBlue,
                        backgroundColor: isSelected ? p.infoBlueFill : p.neutralGreyFill,
                        borderColor: isSelected
                            ? p.infoBlue
                            : (isInstalled ? p.safeGreen.withOpacity(0.75) : p.rimLightEdge),
                        isDisabled: _isFlashing,
                        tooltip:
                            '${rel.tagName}${rel.isLatest ? ' • Latest available' : ''}${isInstalled ? ' • Installed on boat' : ''}',
                        onTap: () => setState(() => _selectedRelease = rel),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      rel.tagName,
                                      style: p.version.copyWith(
                                        color: p.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const SizedBox(width: 6),
                                    _badgeChip(p, 'Selected', RivSemanticTone.infoBlue),
                                  ] else if (rel.isLatest && !isInstalled) ...[
                                    const SizedBox(width: 6),
                                    _badgeChip(p, 'Latest', RivSemanticTone.neutralGrey),
                                  ],
                                ],
                              ),
                            ),
                            if (relCached)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Tooltip(
                                  message: 'Downloaded for offline use',
                                  child: Icon(Icons.cloud_done_outlined, size: 16, color: p.infoBlueText),
                                ),
                              ),
                            if (isInstalled)
                              Tooltip(
                                message: 'Installed on boat',
                                child: Icon(Icons.memory_rounded, size: 16, color: p.safeGreenText),
                              ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),

            // F4: Single changelog per selected version with version name link label (no raw URLs)
            if (selectedRelease != null) ...[
              const SizedBox(height: 12),
              Text('RELEASE NOTES', style: p.sectionLabel),
              const SizedBox(height: 6),
              LiquidGlassLens(
                variant: LiquidGlassVariant.crystalOrb,
                borderRadius: BorderRadius.circular(12),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FirmwareMarkdownBody(
                      markdown: selectedRelease.body.trim().isNotEmpty
                          ? selectedRelease.body
                          : '- Verified firmware build for RivSweep (${selectedRelease.tagName})',
                      releaseTag: selectedRelease.tagName,
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _openUrl(
                        'https://github.com/KhanTafazzul/RivSweep/releases/tag/${selectedRelease.tagName}',
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.open_in_new_rounded, size: 15, color: p.infoBlueText),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${selectedRelease.tagName} changes on GitHub',
                              style: p.secondary.copyWith(
                                color: p.infoBlueText,
                                decoration: TextDecoration.underline,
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
            ],
          ],
        ],
      ),
    );
  }

  /// F5 & L1: Unified Downloads Group ("Download firmware for offline use" + "Check for app updates")
  Widget _buildCard3DownloadsGroup({
    required RivSweepPalette p,
    required BoatProvider boat,
    required GithubRelease? selectedRelease,
    required bool isCached,
    required GithubRelease? latestAppRelease,
  }) {
    final bool isAppUpdateAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(
      latestAppRelease,
      requirePlatformInstaller: true,
    );
    final String installedAppVer = AppSelfUpdateService.instance.installedVersion;

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('DOWNLOADS', style: p.sectionLabel)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isAppUpdateAvail ? p.warnAmberFill : p.safeGreenFill,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isAppUpdateAvail ? p.warnAmber : p.safeGreen,
                  ),
                ),
                child: Text(
                  isAppUpdateAvail && latestAppRelease != null
                      ? 'Update available v${latestAppRelease.cleanVersion}'
                      : 'Up to date (v$installedAppVer)',
                  style: p.pill.copyWith(
                    color: isAppUpdateAvail ? p.warnAmberText : p.safeGreenText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiquidGlassButton(
            width: double.infinity,
            height: 44,
            borderRadius: BorderRadius.circular(12),
            borderColor: isCached ? p.infoBlue : p.rimLightEdge,
            backgroundColor: isCached ? p.infoBlueFill : p.neutralGreyFill,
            isDisabled: selectedRelease == null || isCached || _isDownloadingOffline || _isFlashing,
            tooltip: isCached
                ? 'Firmware already downloaded for offline use'
                : 'Download selected firmware binary for offline use',
            onTap: selectedRelease == null
                ? null
                : () => _downloadOffline(selectedRelease, boat.hardwareTarget),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isCached ? Icons.cloud_done_outlined : Icons.download_for_offline_outlined,
                  size: 18,
                  color: isCached ? p.infoBlueText : p.textPrimary,
                ),
                const SizedBox(width: 8),
                Text(
                  isCached
                      ? 'Downloaded for offline use'
                      : (_isDownloadingOffline ? 'Downloading...' : 'Download firmware for offline use'),
                  style: p.button.copyWith(
                    color: isCached ? p.infoBlueText : p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          LiquidGlassButton(
            width: double.infinity,
            height: 44,
            borderRadius: BorderRadius.circular(12),
            backgroundColor: isAppUpdateAvail ? p.warnAmberFill : p.neutralGreyFill,
            borderColor: isAppUpdateAvail ? p.warnAmber : p.rimLightEdge,
            onTap: () {
              if (isAppUpdateAvail && latestAppRelease != null) {
                AppUpdateDialog.showUpdateModal(context, latestAppRelease);
              } else {
                AppUpdateDialog.checkAndShow(context, userTriggered: true);
              }
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isAppUpdateAvail ? Icons.system_update_rounded : Icons.refresh_rounded,
                  size: 18,
                  color: isAppUpdateAvail ? p.warnAmberText : p.infoBlueText,
                ),
                const SizedBox(width: 8),
                Text(
                  isAppUpdateAvail && latestAppRelease != null
                      ? 'Update app to v${latestAppRelease.cleanVersion}'
                      : 'Check for app updates',
                  style: p.button,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// F6 Sticky bottom Flash bar with F8 hold-to-confirm and explicit disabled reason
  Widget _buildStickyFlashBar({
    required RivSweepPalette p,
    required BoatProvider boat,
    required UsbComPort? activePort,
    required bool isUsbMode,
    required bool hasDeviceConnected,
    required GithubRelease? release,
  }) {
    final String variantModel = BoardDetectorService.instance.effectiveChipLabel;
    final String relTag = release?.tagName ?? 'v1.5.5';
    final bool hasVersion = release != null;
    final bool hasEdition = boat.hardwareTarget.name.isNotEmpty;
    final bool canFlash = hasDeviceConnected && hasVersion && hasEdition && !_isFlashing && !_isDownloadingOffline;

    String? disabledReason;
    if (!hasDeviceConnected) {
      disabledReason = 'Connect RivSweep via USB or Wi-Fi to flash';
    } else if (!hasVersion) {
      disabledReason = 'Select a firmware version first';
    } else if (_isFlashing) {
      disabledReason = 'Flashing firmware...';
    } else if (_isDownloadingOffline) {
      disabledReason = 'Wait for offline download to finish';
    }

    final String buttonLabel = !hasDeviceConnected
        ? 'Hold to flash'
        : (_isFlashing
            ? 'Flashing $variantModel...'
            : 'Hold to flash $relTag ($variantModel)');

    return Container(
      padding: EdgeInsets.fromLTRB(
        widget.inline ? 12 : 0,
        10,
        widget.inline ? 12 : 0,
        widget.inline ? 10 : 0,
      ),
      decoration: BoxDecoration(
        color: p.panelSurface.withOpacity(0.98),
        border: Border(top: BorderSide(color: p.hairlineDivider, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!(_hasWiredFlashedOnce || boat.isConnected))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'First-time upload requires USB wire; later updates support Wi-Fi or USB.',
                style: p.secondary,
              ),
            ),
          if (_errorBanner != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.faultRedFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.faultRed),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, size: 18, color: p.faultRedText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorBanner!,
                        style: p.secondary.copyWith(color: p.textPrimary),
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
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  accentColor: p.safeGreen,
                  isDisabled: !canFlash,
                  tooltip: disabledReason ?? 'Hold 1.5s to flash and verify firmware',
                  onConfirmed: canFlash ? () => _executeFlash(boat, activePort, release) : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isUsbMode ? Icons.usb_rounded : Icons.system_update_alt_rounded,
                        size: 18,
                        color: canFlash ? p.safeGreenText : p.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          buttonLabel,
                          style: p.button,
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
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: p.faultRed,
                  backgroundColor: p.faultRedFill,
                  tooltip: 'Cancel firmware operation',
                  onTap: _cancelActiveOperation,
                  child: Text('Cancel', style: p.button.copyWith(color: p.faultRedText)),
                ),
              ],
            ],
          ),
          if (disabledReason != null) ...[
            const SizedBox(height: 5),
            Text(
              disabledReason,
              style: p.secondary,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (_isFlashing || _isDownloadingOffline || _actionProgress > 0) ...[
            const SizedBox(height: 8),
            LiquidGlassProgressBar(
              value: _actionProgress,
              height: 8,
              activeColor: _errorBanner != null ? p.faultRed : p.safeGreen,
            ),
            if (_statusText.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                _statusText,
                style: p.secondary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
          if (_terminalLogs.isNotEmpty) ...[
            const SizedBox(height: 8),
            LiquidGlassButton(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              borderRadius: BorderRadius.circular(9),
              borderColor: p.rimLightEdge,
              onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('FLASH CONSOLE LOG', style: p.sectionLabel),
                  Icon(
                    _isLogExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: p.textSecondary,
                  ),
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
                      style: p.logTime.copyWith(color: p.textSecondary),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _badgeChip(RivSweepPalette p, String text, RivSemanticTone tone) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: p.fillFor(tone),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.accentFor(tone), width: 1.0),
      ),
      child: Text(
        text,
        style: p.pill.copyWith(color: p.onFillTextFor(tone), fontSize: 12),
      ),
    );
  }

  Widget _statusPill(RivSweepPalette p, String label, IconData icon, RivSemanticTone tone) {
    final color = p.onFillTextFor(tone);
    return Flexible(
      child: LiquidGlassLens(
        variant: LiquidGlassVariant.crystalOrb,
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        accentColor: p.accentFor(tone),
        tintColor: p.fillFor(tone),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: p.pill.copyWith(
                  color: color,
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

/// Lightweight Markdown changelog renderer: strips raw `**` asterisks,
/// renders headings/bullets, and replaces raw URLs with readable labels (F4).
class _FirmwareMarkdownBody extends StatelessWidget {
  final String markdown;
  final String releaseTag;

  const _FirmwareMarkdownBody({
    required this.markdown,
    required this.releaseTag,
  });

  @override
  Widget build(BuildContext context) {
    final p = RivSweepTheme.of(context);
    final lines = markdown.trim().split(RegExp(r'\r?\n')).take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.where((l) => l.trim().isNotEmpty).map((raw) {
        final line = raw.trim();
        if (line.startsWith('#')) {
          final heading = line.replaceFirst(RegExp(r'^#+\s*'), '').replaceAll('**', '');
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(heading, style: p.body.copyWith(fontWeight: FontWeight.w600)),
          );
        }
        final isBullet = line.startsWith('- ') || line.startsWith('* ');
        final cleanLine = isBullet ? '• ${line.substring(2)}' : line;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
            _buildInlineSpans(p, cleanLine),
            style: p.secondary,
          ),
        );
      }).toList(),
    );
  }

  TextSpan _buildInlineSpans(RivSweepPalette p, String input) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*]+\*\*|\[[^\]]+\]\(https?://[^\s\)]+\)|`?https?://[^\s\)`]+`?)');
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
            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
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
              style: TextStyle(
                color: p.infoBlueText,
                decoration: TextDecoration.underline,
                fontWeight: FontWeight.w500,
              ),
              recognizer: TapGestureRecognizer()..onTap = () => _openUrl(url),
            ),
          );
        } else {
          spans.add(TextSpan(text: tok));
        }
      } else {
        // F4: Never display raw URLs inline; show clean readable link label
        final cleanUrl = tok.replaceAll('`', '');
        spans.add(
          TextSpan(
            text: '$releaseTag release notes',
            style: TextStyle(
              color: p.infoBlueText,
              decoration: TextDecoration.underline,
            ),
            recognizer: TapGestureRecognizer()..onTap = () => _openUrl(cleanUrl),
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
