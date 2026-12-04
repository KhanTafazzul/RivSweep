import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/app_self_update_service.dart';
import '../services/board_detector_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import '../services/wifi_ota_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/chip_variant_selector.dart';
import '../widgets/liquid_glass.dart';

/// Clean 3-Card Liquid Glass ESP32 Firmware Center:
/// Card 1: Target Boat, Auto-Detected USB/Wi-Fi Status, Hardware Edition (Std / 4" / 7") & Owner About Info
/// Card 2: Inline Horizontal Firmware Version Pills (GitHub Releases) + Offline Cache
/// Card 3: Single Smart Flash Action (`FLASH & AUTO-CONNECT VIA USB`, `UPDATE VIA WI-FI OTA`, or `DOWNLOAD OFFLINE`)
class EspFirmwareCenterPage extends StatefulWidget {
  const EspFirmwareCenterPage({super.key});

  static Future<void> open(BuildContext context) async {
    await pushLiquidGlassOverlayRoute<void>(context, const EspFirmwareCenterPage());
  }

  @override
  State<EspFirmwareCenterPage> createState() => _EspFirmwareCenterPageState();
}

class _EspFirmwareCenterPageState extends State<EspFirmwareCenterPage> {
  late final TextEditingController _boatNameCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _whatsappCtrl;
  late final TextEditingController _instagramCtrl;
  late final TextEditingController _emailCtrl;

  List<GithubRelease> _releases = [];
  GithubRelease? _selectedRelease;
  bool _isLoadingReleases = false;
  final Map<String, bool> _cachedAssetsMap = {};

  bool _showOwnerProfile = false;
  bool _isDownloadingOffline = false;
  bool _isFlashing = false;
  double _actionProgress = 0.0;
  String _statusText = '';
  String? _errorBanner;
  bool _isLogExpanded = false;
  bool _usbSuccessReadyNext = false;
  final List<String> _terminalLogs = [];

  @override
  void initState() {
    super.initState();
    final boat = context.read<BoatProvider>();
    _boatNameCtrl = TextEditingController(text: boat.boatName);
    _mobileCtrl = TextEditingController(text: boat.ownerMobile);
    _whatsappCtrl = TextEditingController(text: boat.ownerWhatsapp);
    _instagramCtrl = TextEditingController(text: boat.ownerInstagram);
    _emailCtrl = TextEditingController(text: boat.ownerEmail);

    UsbFlashService.instance.scanNow();
    BoardDetectorService.instance.startWatching();
    _loadReleases(forceRefresh: false);
  }

  @override
  void dispose() {
    _boatNameCtrl.dispose();
    _mobileCtrl.dispose();
    _whatsappCtrl.dispose();
    _instagramCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  String _cacheKey(GithubRelease rel, Esp32HardwareTarget target, String variantSlug) =>
      '${rel.tagName}_${target.name}_$variantSlug';

  Future<void> _loadReleases({bool forceRefresh = false}) async {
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
        bool ok = false;
        if (factoryAsset != null) {
          ok = await GithubReleaseService.instance.isAssetCached(rel.tagName, factoryAsset.name);
        } else if (otaAsset != null) {
          ok = await GithubReleaseService.instance.isAssetCached(rel.tagName, otaAsset.name);
        }
        cacheStatus[_cacheKey(rel, target, variantSlug)] = ok;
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
            _selectedRelease = list.firstWhere(
              (r) => r.tagName == _selectedRelease!.tagName,
              orElse: () => list.isNotEmpty ? list.first : _selectedRelease!,
            );
          }
          _isLoadingReleases = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingReleases = false);
    }
  }

  void _syncOwnerFieldsToProvider(BoatProvider boat) {
    boat.setBoatName(_boatNameCtrl.text.trim());
    boat.setOwnerProfile(
      mobile: _mobileCtrl.text,
      whatsapp: _whatsappCtrl.text,
      instagram: _instagramCtrl.text,
      email: _emailCtrl.text,
    );
  }

  Future<void> _downloadForOffline(GithubRelease release, Esp32HardwareTarget target) async {
    setState(() {
      _isDownloadingOffline = true;
      _errorBanner = null;
      _actionProgress = 0.05;
      _statusText = 'Downloading offline firmware assets (${release.tagName})...';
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
                'No firmware build found for ${BoardDetectorService.instance.effectiveChipLabel} in this release. Select a release that includes $variantSlug.';
          });
        }
        return;
      }
      if (factoryAsset != null) {
        await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: factoryAsset,
          onProgress: (p) {
            if (mounted) {
              setState(() {
                _actionProgress = p * 0.55;
                _statusText = 'Caching ${factoryAsset.name} (${(p * 100).round()}%)...';
              });
            }
          },
        );
      }
      if (otaAsset != null) {
        await GithubReleaseService.instance.downloadAsset(
          tagName: release.tagName,
          asset: otaAsset,
          onProgress: (p) {
            if (mounted) {
              setState(() {
                _actionProgress = 0.55 + (p * 0.45);
                _statusText = 'Caching ${otaAsset.name} (${(p * 100).round()}%)...';
              });
            }
          },
        );
      }
      if (mounted) {
        final variantSlug = BoardDetectorService.instance.effectiveChipSlug;
        setState(() {
          _isDownloadingOffline = false;
          _actionProgress = 1.0;
          _cachedAssetsMap[_cacheKey(release, target, variantSlug)] = true;
          _statusText = 'Saved ${release.tagName} (${target.shortLabel}) for offline river use.';
        });
        LiquidGlassToast.show(
          context,
          'Cached ${release.tagName} offline!',
          icon: Icons.offline_pin_rounded,
          accentColor: LiquidGlassTheme.accentRiverOlive,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloadingOffline = false;
          _actionProgress = 0.0;
          _errorBanner = 'Offline download failed: $e';
        });
      }
    }
  }

  Future<void> _executePrimaryAction(
    BoatProvider boat,
    UsbComPort? usbPort,
    GithubRelease? release,
  ) async {
    if (release == null) return;
    _syncOwnerFieldsToProvider(boat);

    if (usbPort != null) {
      await _runUsbFlashAndAutoConnect(boat, usbPort, release);
    } else if (boat.isConnected) {
      await _runWirelessOta(boat, release);
    } else {
      await _downloadForOffline(release, boat.hardwareTarget);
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
      _usbSuccessReadyNext = false;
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
          if (!mounted) return;
          setState(() {
            if (prog >= 0) _actionProgress = prog;
            _statusText = line;
            _terminalLogs.add(line);
          });
        },
      );

      if (!mounted) return;

      if (!result.success) {
        setState(() {
          _actionProgress = 0.0;
          _errorBanner = result.errorBanner ?? 'USB flash failed on ${usbPort.port}.';
          _isLogExpanded = true; // Auto-expand console on any failure
        });
        return;
      }

      setState(() {
        _actionProgress = 0.98;
        _statusText = 'Firmware Installed! Connecting ESP32 to Computer...';
        _terminalLogs.add('Firmware Installed! Connecting ESP32 to Computer...');
      });

      final boatName = _boatNameCtrl.text.trim().isNotEmpty ? _boatNameCtrl.text.trim() : boat.boatName;
      final linked = await boat.completeUsbPostFlashConnection(
        port: usbPort.port,
        boatName: boatName,
      );

      if (!mounted) return;
      final postSlug = BoardDetectorService.instance.effectiveChipSlug;
      setState(() {
        _actionProgress = 1.0;
        _usbSuccessReadyNext = true;
        _cachedAssetsMap[_cacheKey(release, boat.hardwareTarget, postSlug)] = true;
        _statusText = linked
            ? 'Connected to $boatName! Ready to drive.'
            : 'Firmware installed on $boatName.';
      });

      // Automatically return to Home Map Screen with confirmation toast
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      LiquidGlassToast.show(
        context,
        'Connected to $boatName! Ready to drive.',
        icon: Icons.verified_rounded,
        accentColor: LiquidGlassTheme.accentRiverOlive,
      );
    } catch (e) {
      if (mounted) {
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
        if (!mounted) return;
        setState(() {
          _actionProgress = p.progress;
          _statusText = p.message;
          _terminalLogs.add(p.message);
        });
      },
    );

    if (!mounted) return;
    setState(() {
      _isFlashing = false;
      if (!ok) {
        _errorBanner = _statusText;
        _isLogExpanded = true;
      }
    });

    if (ok) {
      // Also dispatch latest NVS boat identity & owner profile cleanly
      boat.saveNvsConfig(
        boatName: _boatNameCtrl.text,
        ssid: boat.softApSsid,
        password: boat.softApPass,
        psk: boat.crypto.presharedKey,
      );
      LiquidGlassToast.show(
        context,
        'ESP32 updated wirelessly to ${release.tagName}!',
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
              builder: (context, manualChipOverride, ___) {
                final ports = UsbFlashService.instance.detectedPorts;
                final isUsbMode = activeUsbPort != null && !kIsWeb && Platform.isWindows;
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
                              child: Column(
                                children: [
                                  // Clean Header
                                  Row(
                                    children: [
                                      LiquidGlassLens(
                                        variant: LiquidGlassVariant.crystalOrb,
                                        width: 42,
                                        height: 42,
                                        borderRadius: BorderRadius.circular(14),
                                        accentColor: LiquidGlassTheme.accentRiverOlive,
                                        child: const Icon(
                                          Icons.memory_rounded,
                                          color: LiquidGlassTheme.accentRiverOlive,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'ESP32 FIRMWARE CENTER',
                                              style: LiquidGlassTheme.appTitle,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'Auto-Detect USB Wire • Wireless River OTA • Owner Profile',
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
                                        tooltip: 'Close Firmware Center',
                                        child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),

                                  // 3-Card Body
                                  Expanded(
                                    child: ListView(
                                      physics: const BouncingScrollPhysics(),
                                      children: [
                                        _buildCard1TargetBoat(
                                          boat,
                                          activeUsbPort,
                                          ports,
                                          isUsbMode,
                                          effectiveBoard,
                                          isProbingBoard,
                                        ),
                                        const SizedBox(height: 12),
                                        _buildCard2VersionPills(boat, selectedRelease, isCached, variantSlug),
                                        const SizedBox(height: 12),
                                        _buildCard3SmartFlashAction(
                                          boat,
                                          activeUsbPort,
                                          isUsbMode,
                                          selectedRelease,
                                          effectiveBoard,
                                        ),
                                        const SizedBox(height: 12),
                                        _buildAppUpdateCard(appUpdateRelease ?? selectedRelease),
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
              },
            );
          },
        );
      },
    );
  }

  // ====================================================================
  // CARD 1: Target Boat, Auto-Detected Status, Hardware Edition & Owner Info
  // ====================================================================
  Widget _buildCard1TargetBoat(
    BoatProvider boat,
    UsbComPort? activePort,
    List<UsbComPort> ports,
    bool isUsbMode,
    DetectedEspBoard? detectedBoard,
    bool isProbingBoard,
  ) {
    final Color statusColor;
    final String statusText;
    final IconData statusIcon;

    if (isUsbMode && activePort != null) {
      statusColor = LiquidGlassTheme.accentRiverOlive;
      statusIcon = Icons.usb_rounded;
      if (isProbingBoard) {
        statusText = 'DETECTING ESP32 BOARD VARIANT ON ${activePort.port}...';
      } else if (detectedBoard != null) {
        statusText = '${detectedBoard.fullProfileLabel} • USB WIRE MODE';
      } else {
        statusText = 'ESP32 Detected on ${activePort.port} • USB WIRE MODE';
      }
    } else if (boat.isConnected) {
      statusColor = LiquidGlassTheme.accentCyanNav;
      statusIcon = Icons.wifi_rounded;
      final boardSuffix = detectedBoard != null ? ' • ${detectedBoard.fullProfileLabel}' : '';
      statusText = 'Connected via Wi-Fi: ${boat.boatName} • v${boat.telemetry.fwVer}$boardSuffix';
    } else {
      statusColor = LiquidGlassTheme.accentAmberWarn;
      statusIcon = Icons.usb_off_rounded;
      statusText = 'No ESP32 Connected — Plug USB or Join Boat Wi-Fi';
    }

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('TARGET BOAT & CONNECTION', style: LiquidGlassTheme.sectionHeader),
              ),
              _statusPill(statusText, statusIcon, statusColor),
            ],
          ),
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

          // Boat Name Input
          LiquidGlassInput(
            controller: _boatNameCtrl,
            label: 'Boat Name (Saved onto ESP32)',
            onChanged: (v) => boat.setBoatName(v),
            trailing: const Icon(Icons.directions_boat_outlined, size: 16, color: LiquidGlassTheme.accentCyanNav),
          ),
          const SizedBox(height: 10),

          // Auto-Detected Chip Variant + Manual Fallback Override Selector
          ChipVariantSelector(
            isDisabled: _isFlashing || _isDownloadingOffline,
            onChanged: (_) => _loadReleases(forceRefresh: false),
          ),
          const SizedBox(height: 10),

          // Hardware Firmware Variant Selector (Standard / 4" Touch / 7" Touch)
          const Text('ESP32 HARDWARE EDITION', style: LiquidGlassTheme.sectionHeader),
          const SizedBox(height: 6),
          Row(
            children: Esp32HardwareTarget.values.map((edition) {
              final selected = boat.hardwareTarget == edition;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: edition == Esp32HardwareTarget.display7Inch ? 0 : 6),
                  child: LiquidGlassButton(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    borderRadius: BorderRadius.circular(10),
                    isSelected: selected,
                    activeColor: LiquidGlassTheme.accentCyanNav,
                    isDisabled: _isFlashing,
                    onTap: () {
                      boat.setHardwareTarget(edition);
                      _loadReleases(forceRefresh: false);
                    },
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        edition.shortLabel,
                        style: TextStyle(
                          color: selected ? Colors.white : LiquidGlassTheme.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),

          // Inline Owner Contact Profile (Added While Flashing -> 3x-Tap About Page on Touch Display)
          LiquidGlassButton(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            borderRadius: BorderRadius.circular(10),
            borderColor: Colors.white24,
            onTap: () => setState(() => _showOwnerProfile = !_showOwnerProfile),
            child: Row(
              children: [
                const Icon(Icons.contact_phone_outlined, size: 14, color: LiquidGlassTheme.accentCyanNav),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _mobileCtrl.text.trim().isNotEmpty
                        ? 'Owner About Info (${_mobileCtrl.text.trim()}) • Saved on Flash'
                        : 'Add Owner Mobile, WhatsApp, Instagram & Email (Shown on 3x-Tap About Page)',
                    style: const TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  _showOwnerProfile ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: LiquidGlassTheme.textSecondary,
                ),
              ],
            ),
          ),
          if (_showOwnerProfile) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: LiquidGlassInput(
                    controller: _mobileCtrl,
                    label: 'Mobile Number',
                    onChanged: (_) => _syncOwnerFieldsToProvider(boat),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LiquidGlassInput(
                    controller: _whatsappCtrl,
                    label: 'WhatsApp Number',
                    onChanged: (_) => _syncOwnerFieldsToProvider(boat),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: LiquidGlassInput(
                    controller: _instagramCtrl,
                    label: 'Instagram ID',
                    onChanged: (_) => _syncOwnerFieldsToProvider(boat),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LiquidGlassInput(
                    controller: _emailCtrl,
                    label: 'Email Address',
                    onChanged: (_) => _syncOwnerFieldsToProvider(boat),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ====================================================================
  // CARD 2: Inline Horizontal Version Pills + Offline Cache
  // ====================================================================
  Widget _buildCard2VersionPills(
    BoatProvider boat,
    GithubRelease? selectedRelease,
    bool isCached,
    String variantSlug,
  ) {
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cloud_download_outlined, size: 16, color: LiquidGlassTheme.accentRiverOlive),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'FIRMWARE VERSION (KhanTafazzul/rivsweep)',
                  style: LiquidGlassTheme.sectionHeader,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LiquidGlassButton(
                height: 30,
                borderRadius: BorderRadius.circular(9),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                borderColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.5),
                isDisabled: _isLoadingReleases || _isFlashing,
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
            // Inline Horizontal Version Pills (Zero Blocking Modal!)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _releases.map((rel) {
                  final isSel = selectedRelease?.tagName == rel.tagName;
                  final relCached = _cachedAssetsMap[_cacheKey(rel, boat.hardwareTarget, variantSlug)] == true;
                  final label = rel.isLatest ? '${rel.tagName} Latest' : rel.tagName;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LiquidGlassButton(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      borderRadius: BorderRadius.circular(11),
                      isSelected: isSel,
                      activeColor: LiquidGlassTheme.accentRiverOlive,
                      isDisabled: _isFlashing,
                      onTap: () => setState(() => _selectedRelease = rel),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (relCached) ...[
                            const Icon(Icons.offline_pin_rounded, size: 13, color: LiquidGlassTheme.accentRiverOlive),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            label,
                            style: TextStyle(
                              color: isSel ? Colors.white : LiquidGlassTheme.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (selectedRelease != null) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      selectedRelease.body.trim().isNotEmpty
                          ? selectedRelease.body.split('\n').first.trim()
                          : 'Dual-bank OTA + USB factory bundle with 15s hardware rollback watchdog.',
                      style: LiquidGlassTheme.body.copyWith(fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  LiquidGlassButton(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    borderRadius: BorderRadius.circular(10),
                    borderColor: isCached
                        ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.6)
                        : Colors.white24,
                    isDisabled: isCached || _isDownloadingOffline || _isFlashing,
                    onTap: () => _downloadForOffline(selectedRelease, boat.hardwareTarget),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isCached ? Icons.check_circle_outline : Icons.download_for_offline_outlined,
                          size: 14,
                          color: isCached ? LiquidGlassTheme.accentRiverOlive : Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isCached ? 'OFFLINE READY' : 'DOWNLOAD OFFLINE',
                          style: TextStyle(
                            color: isCached ? LiquidGlassTheme.accentRiverOlive : Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ====================================================================
  // CARD 3: Single Smart Flash Action, Error Banner & Collapsible Log
  // ====================================================================
  Widget _buildCard3SmartFlashAction(
    BoatProvider boat,
    UsbComPort? activePort,
    bool isUsbMode,
    GithubRelease? release,
    DetectedEspBoard? detectedBoard,
  ) {
    final String primaryLabel;
    final IconData primaryIcon;
    final Color primaryColor;
    final String variantModel = BoardDetectorService.instance.effectiveChipLabel;
    final String relTag = release?.tagName ?? 'v1.3.1';

    if (isUsbMode && activePort != null) {
      primaryLabel = _isFlashing
          ? 'FLASHING $variantModel VIA USB (${activePort.port})...'
          : 'FLASH $relTag ($variantModel) & AUTO-CONNECT';
      primaryIcon = Icons.usb_rounded;
      primaryColor = LiquidGlassTheme.accentRiverOlive;
    } else if (boat.isConnected) {
      primaryLabel = _isFlashing
          ? 'UPDATING $variantModel OVER WI-FI OTA...'
          : 'UPDATE $relTag ($variantModel) VIA WI-FI OTA';
      primaryIcon = Icons.wifi_protected_setup_rounded;
      primaryColor = LiquidGlassTheme.accentCyanNav;
    } else {
      primaryLabel = _isDownloadingOffline ? 'DOWNLOADING OFFLINE...' : 'DOWNLOAD FOR OFFLINE USE';
      primaryIcon = Icons.download_for_offline_rounded;
      primaryColor = LiquidGlassTheme.accentAmberWarn;
    }

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                child: LiquidGlassButton(
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  backgroundColor: primaryColor.withOpacity(0.24),
                  borderColor: primaryColor,
                  isDisabled: release == null || _isFlashing || _isDownloadingOffline,
                  onTap: () => _executePrimaryAction(boat, activePort, release),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(primaryIcon, size: 18, color: primaryColor),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          primaryLabel,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_usbSuccessReadyNext) ...[
                const SizedBox(width: 8),
                LiquidGlassButton(
                  height: 48,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: LiquidGlassTheme.accentRiverOlive,
                  onTap: () {
                    boat.incrementUsbBoatCounter();
                    setState(() {
                      _boatNameCtrl.text = boat.boatName;
                      _usbSuccessReadyNext = false;
                      _actionProgress = 0.0;
                      _statusText = 'Ready for ${boat.boatName}. Connect next ESP32.';
                    });
                  },
                  child: const Text(
                    'FLASH ANOTHER BOAT',
                    style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 11, fontWeight: FontWeight.bold),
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
                  : primaryColor,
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
            const SizedBox(height: 10),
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

  Widget _buildAppUpdateCard(GithubRelease? latestRelease) {
    final bool isAvail = AppSelfUpdateService.instance.isAppUpdateAvailable(
      latestRelease,
      requirePlatformInstaller: true,
    );
    final bool isAndroid = !kIsWeb && Platform.isAndroid;
    final String installedVer = AppSelfUpdateService.instance.installedVersion;

    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      accentColor: isAvail ? LiquidGlassTheme.accentRiverOlive : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.system_update_rounded, size: 16, color: LiquidGlassTheme.accentCyanNav),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'RIVSWEEP GCS APP UPDATE',
                  style: LiquidGlassTheme.sectionHeader,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'Installed v$installedVer',
                style: const TextStyle(
                  color: LiquidGlassTheme.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: LiquidGlassButton(
                  height: 42,
                  borderRadius: BorderRadius.circular(12),
                  backgroundColor: isAvail
                      ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.24)
                      : LiquidGlassTheme.accentCyanNav.withOpacity(0.18),
                  borderColor: isAvail
                      ? LiquidGlassTheme.accentRiverOlive
                      : LiquidGlassTheme.accentCyanNav,
                  onTap: () {
                    if (isAvail && latestRelease != null) {
                      AppUpdateDialog.showUpdateModal(context, latestRelease);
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
                        color: isAvail
                            ? LiquidGlassTheme.accentRiverOlive
                            : LiquidGlassTheme.accentCyanNav,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          isAvail && latestRelease != null
                              ? (isAndroid
                                  ? '1-CLICK DOWNLOAD & INSTALL v${latestRelease.cleanVersion}'
                                  : 'UPDATE APP TO v${latestRelease.cleanVersion}')
                              : 'CHECK FOR APP UPDATES',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (latestRelease != null) ...[
                const SizedBox(width: 8),
                LiquidGlassButton(
                  height: 42,
                  borderRadius: BorderRadius.circular(12),
                  borderColor: Colors.white24,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onTap: () => AppUpdateDialog.showUpdateModal(context, latestRelease),
                  child: const Text(
                    'ALL FORMATS',
                    style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
