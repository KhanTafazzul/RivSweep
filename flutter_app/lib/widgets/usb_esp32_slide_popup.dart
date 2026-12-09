import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/board_detector_service.dart';
import '../services/database_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import 'chip_variant_selector.dart';
import 'liquid_glass.dart';

enum _UsbPopupAction {
  updateFirmware,
  reinstallFirmware,
  rollbackFirmware,
}

/// Global left-hand slide-in Liquid Glass popup that triggers whenever an ESP32 board
/// is plugged into USB (or hot-swapped) while RivSweep GCS is open.
class UsbEsp32SlidePopup extends StatefulWidget {
  final Future<UsbFlashResult> Function({
    required String port,
    required GithubRelease release,
    required String variantSlug,
    required String variantLabel,
    required bool preferOfflineCacheOnly,
  })? flashRunnerForTest;

  const UsbEsp32SlidePopup({
    super.key,
    this.flashRunnerForTest,
  });

  @override
  State<UsbEsp32SlidePopup> createState() => _UsbEsp32SlidePopupState();
}

class _UsbEsp32SlidePopupState extends State<UsbEsp32SlidePopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideCtrl;
  late final Animation<Offset> _slideOffset;
  late final Animation<double> _fadeAnim;
  late final TextEditingController _boatNameCtrl;

  List<GithubRelease> _releases = [];
  GithubRelease? _latestRelease;
  Set<String> _cachedTags = {};
  String? _dismissedSignature;
  int _lastSeenHotPlugSeq = 0;

  bool _isVisible = false;
  bool _isFlashing = false;
  bool _isConnectedDone = false;
  bool _isLogExpanded = false;
  bool _showRollbackPicker = false;
  double _progress = 0.0;
  String _stepText = '';
  String? _errorText;
  String _connectedBoatName = '';
  final List<String> _logs = [];
  _UsbPopupAction? _lastAction;
  GithubRelease? _lastTargetRelease;
  Timer? _autoDismissTimer;

  @override
  void initState() {
    super.initState();
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _slideOffset = Tween<Offset>(
      begin: const Offset(-1.15, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideCtrl,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    ));
    _fadeAnim = CurvedAnimation(
      parent: _slideCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeIn,
    );

    final boat = context.read<BoatProvider>();
    _boatNameCtrl = TextEditingController(text: boat.boatName);

    UsbFlashService.instance.activePortNotifier.addListener(_onHardwareStateChanged);
    BoardDetectorService.instance.detectedBoardNotifier.addListener(_onHardwareStateChanged);
    BoardDetectorService.instance.isProbingNotifier.addListener(_onHardwareStateChanged);
    BoardDetectorService.instance.manualChipSlugNotifier.addListener(_onChipSelectionChanged);
    _loadReleases();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onHardwareStateChanged();
    });
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    UsbFlashService.instance.activePortNotifier.removeListener(_onHardwareStateChanged);
    BoardDetectorService.instance.detectedBoardNotifier.removeListener(_onHardwareStateChanged);
    BoardDetectorService.instance.isProbingNotifier.removeListener(_onHardwareStateChanged);
    BoardDetectorService.instance.manualChipSlugNotifier.removeListener(_onChipSelectionChanged);
    _slideCtrl.dispose();
    _boatNameCtrl.dispose();
    super.dispose();
  }

  void _onChipSelectionChanged() {
    unawaited(_refreshCachedTags());
    if (mounted) setState(() {});
  }

  Future<void> _loadReleases() async {
    try {
      final list = await GithubReleaseService.instance.fetchReleases(forceRefresh: false);
      if (mounted && list.isNotEmpty) {
        setState(() {
          _releases = list;
          _latestRelease = list.first;
        });
      }
      await _refreshCachedTags();
    } catch (_) {}
  }

  Future<void> _refreshCachedTags() async {
    try {
      final boat = mounted ? context.read<BoatProvider>() : null;
      final chipSlug = BoardDetectorService.instance.effectiveChipSlug;
      final tags = await GithubReleaseService.instance.listCachedTagsForVariant(
        chipSlug,
        hardwareTarget: boat?.hardwareTarget ?? Esp32HardwareTarget.standard,
      );
      if (mounted) {
        setState(() => _cachedTags = tags);
      }
    } catch (_) {}
  }

  String? _currentSignature(UsbComPort? port, DetectedEspBoard? board) {
    if (board?.comPort != null && board!.comPort!.isNotEmpty) {
      return '${board.comPort}|${board.macAddress ?? board.pnpDeviceId}|${board.chipVariantSlug}';
    }
    if (port != null) {
      return '${port.port}|${port.pnpDeviceId}';
    }
    return null;
  }

  void _onHardwareStateChanged() {
    if (!mounted) return;
    final port = UsbFlashService.instance.activePortNotifier.value;
    final board = BoardDetectorService.instance.detectedBoardNotifier.value;
    final seq = BoardDetectorService.instance.hotPlugEventSeq;
    final sig = _currentSignature(port, board);

    if (sig == null) {
      _dismissedSignature = null;
      _hidePopup();
      return;
    }

    if (seq != _lastSeenHotPlugSeq) {
      _lastSeenHotPlugSeq = seq;
      _dismissedSignature = null;
    }

    if (_dismissedSignature == sig) {
      return;
    }

    if (_releases.isEmpty) {
      unawaited(_loadReleases());
    } else {
      unawaited(_refreshCachedTags());
    }

    if (!_isVisible) {
      setState(() {
        _isVisible = true;
        _isConnectedDone = false;
        _showRollbackPicker = false;
        _errorText = null;
      });
      _slideCtrl.forward();
    } else {
      setState(() {});
    }
  }

  void _hidePopup({bool manualDismiss = false}) {
    _autoDismissTimer?.cancel();
    if (manualDismiss) {
      final port = UsbFlashService.instance.activePortNotifier.value;
      final board = BoardDetectorService.instance.detectedBoardNotifier.value;
      _dismissedSignature = _currentSignature(port, board);
    }
    if (!_isVisible && _slideCtrl.isDismissed) return;
    _slideCtrl.reverse().then((_) {
      if (mounted &&
          (_slideCtrl.isDismissed ||
              _dismissedSignature != null ||
              _currentSignature(
                    UsbFlashService.instance.activePortNotifier.value,
                    BoardDetectorService.instance.detectedBoardNotifier.value,
                  ) ==
                  null)) {
        setState(() {
          _isVisible = false;
          _isFlashing = false;
          _isConnectedDone = false;
          _showRollbackPicker = false;
          _errorText = null;
          _progress = 0.0;
          _stepText = '';
          _logs.clear();
        });
      }
    });
  }

  List<GithubRelease> _buildRollbackCandidates() {
    final seen = <String>{};
    final list = <GithubRelease>[];
    final source = _releases.isNotEmpty ? _releases : GithubReleaseService.instance.releases;

    for (final rel in source) {
      if (seen.add(rel.tagName)) {
        list.add(rel);
      }
    }
    for (final cachedTag in _cachedTags) {
      if (seen.add(cachedTag)) {
        list.add(GithubRelease(
          id: cachedTag.hashCode,
          tagName: cachedTag,
          name: 'Offline Cached $cachedTag',
          body: 'Cached locally on disk for offline rollback.',
          publishedAt: DateTime.now(),
          isLatest: false,
          assets: const [],
        ));
      }
    }
    if (list.length > 1) {
      return list.sublist(1);
    }
    return list;
  }

  Future<void> _executeAction(
    _UsbPopupAction action, {
    GithubRelease? overrideRelease,
  }) async {
    if (_isFlashing) return;
    final boat = context.read<BoatProvider>();
    final port = UsbFlashService.instance.activePortNotifier.value;
    var board = BoardDetectorService.instance.detectedBoardNotifier.value;
    final comPort = board?.comPort ?? port?.port;
    if (comPort == null || comPort.isEmpty) return;

    try {
      if (_releases.isEmpty) {
        _releases = GithubReleaseService.instance.releases;
        if (_releases.isNotEmpty) {
          _latestRelease = _releases.first;
        } else if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
          setState(() {
            _isFlashing = true;
            _isConnectedDone = false;
            _showRollbackPicker = false;
            _errorText = null;
            _progress = 0.03;
            _stepText = '1/3 Preparing release catalog...';
          });
          await _loadReleases().timeout(const Duration(seconds: 2), onTimeout: () {});
        }
      }
      if (!mounted) return;

      final release = overrideRelease ??
          _latestRelease ??
          (_releases.isNotEmpty
              ? _releases.first
              : GithubRelease(
                  id: 1,
                  tagName: 'v1.0.0',
                  name: 'RivSweep v1.0.0',
                  body: '',
                  publishedAt: DateTime.now(),
                  isLatest: true,
                  assets: const [],
                ));

      final detector = BoardDetectorService.instance;
      if (detector.manualChipSlug == null &&
          (board == null || !board.isProbedFromEsptool)) {
        setState(() {
          _isFlashing = true;
          _isConnectedDone = false;
          _showRollbackPicker = false;
          _errorText = null;
          _progress = 0.04;
          _stepText = '1/3 Detecting exact board variant on $comPort...';
          _logs.clear();
        });
        board = await detector.probeBoardVariant(comPort, portInfo: port) ?? board;
      }

      if (!mounted) return;
      final variantSlug = detector.effectiveChipSlug;
      final variantLabel = detector.effectiveChipLabel;
      final preferOfflineOnly =
          action == _UsbPopupAction.reinstallFirmware ||
          (action == _UsbPopupAction.rollbackFirmware &&
              _cachedTags.contains(release.tagName));
      final preserveExistingNvs = action == _UsbPopupAction.updateFirmware;

      setState(() {
        _lastAction = action;
        _lastTargetRelease = release;
        _isFlashing = true;
        _isConnectedDone = false;
        _showRollbackPicker = false;
        _errorText = null;
        _progress = 0.06;
        _stepText = '1/3 Preparing $variantLabel (${release.tagName}) binary...';
        _logs.clear();
      });

      final UsbFlashResult result;
      if (widget.flashRunnerForTest != null) {
        result = await widget.flashRunnerForTest!(
          port: comPort,
          release: release,
          variantSlug: variantSlug,
          variantLabel: variantLabel,
          preferOfflineCacheOnly: preferOfflineOnly,
        );
      } else {
        result = await UsbFlashService.instance.flashFirmwareViaUsb(
          port: comPort,
          release: release,
          hardwareTarget: boat.hardwareTarget,
          detectedVariantSlug: variantSlug,
          detectedVariantLabel: variantLabel,
          preferOfflineCacheOnly: preferOfflineOnly,
          onProgress: (prog, line) {
            if (!mounted) return;
            setState(() {
              if (prog >= 0) _progress = prog;
              if (prog >= 0.22 && prog < 0.95) {
                _stepText = '2/3 Flashing $variantLabel via USB $comPort...';
              } else if (prog >= 0.95) {
                _stepText = '3/3 Connecting Boat to Computer...';
              } else if (line.isNotEmpty) {
                _stepText = line;
              }
              _logs.add(line);
            });
          },
        );
      }

      if (!mounted) return;
      if (!result.success) {
        setState(() {
          _progress = 0.0;
          _errorText = result.errorBanner ?? 'USB flash failed on $comPort.';
          if (_logs.isEmpty && result.logs.isNotEmpty) {
            _logs.addAll(result.logs);
          }
        });
        return;
      }

      setState(() {
        _progress = 0.97;
        _stepText = '3/3 Connecting Boat to Computer...';
      });

      final typedName = _boatNameCtrl.text.trim().isNotEmpty
          ? _boatNameCtrl.text.trim()
          : boat.boatName;
      if (!preserveExistingNvs) {
        boat.setBoatName(typedName);
      }

      if (widget.flashRunnerForTest == null) {
        await boat.completeUsbPostFlashConnection(
          port: comPort,
          boatName: typedName,
          preserveExistingNvs: preserveExistingNvs,
        );
      }

      if (!mounted) return;
      await DatabaseService.instance.saveSetting('has_wired_flashed_esp32', 'true');
      setState(() {
        _isConnectedDone = true;
        _progress = 1.0;
        _connectedBoatName = typedName;
        _stepText = 'CONNECTED TO ${typedName.toUpperCase()}';
      });
      unawaited(_refreshCachedTags());

      _autoDismissTimer?.cancel();
      _autoDismissTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) {
          _hidePopup(manualDismiss: true);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _progress = 0.0;
          _errorText = 'USB flash failed on $comPort: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isFlashing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < 520 && mq.size.height < 420) {
      return const SizedBox.shrink();
    }

    final port = UsbFlashService.instance.activePortNotifier.value;
    final board = BoardDetectorService.instance.detectedBoardNotifier.value;
    final isProbing = BoardDetectorService.instance.isProbingNotifier.value;

    if (!_isVisible && _slideCtrl.isDismissed) {
      return const SizedBox.shrink();
    }

    final bool isPhone = mq.size.width < 600;
    final comPort = board?.comPort ?? port?.port ?? 'USB';
    final releaseTag = _latestRelease?.tagName ?? 'v1.3.1';
    final detector = BoardDetectorService.instance;
    final hwBadge = isProbing && detector.manualChipSlug == null
        ? 'DETECTING ESP32 BOARD VARIANT ON $comPort...'
        : (detector.manualChipSlug != null
            ? '${detector.effectiveChipLabel} • MANUAL • $comPort'
            : (board != null ? board.compactBadgeLabel : 'ESP32 • $comPort'));

    final card = SlideTransition(
      position: _slideOffset,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: mq.size.height - (isPhone ? 92 : 102)),
            child: LiquidGlassLens(
              variant: LiquidGlassVariant.frostedSheet,
              customBlur: 15.0,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.all(14),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: Glowing Green USB Dot + ESP32 CONNECTED ON COMx + Close X Orb
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: LiquidGlassTheme.accentRiverOlive,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: LiquidGlassTheme.accentRiverOlive.withOpacity(0.8),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'ESP32 CONNECTED ON $comPort',
                            style: LiquidGlassTheme.sectionHeader,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        LiquidGlassOrb(
                          size: 30,
                          onTap: _isFlashing ? null : () => _hidePopup(manualDismiss: true),
                          tooltip: 'Dismiss USB Popup',
                          child: const Icon(Icons.close_rounded, color: Colors.white70, size: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Hardware Variant Badge + Release Tag Pill
                    Row(
                      children: [
                        Expanded(
                          child: LiquidGlassLens(
                            variant: LiquidGlassVariant.crystalOrb,
                            customBlur: 5.0,
                            borderRadius: BorderRadius.circular(10),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            accentColor: isProbing && detector.manualChipSlug == null
                                ? LiquidGlassTheme.accentCyanNav
                                : LiquidGlassTheme.accentRiverOlive,
                            child: Text(
                              hwBadge,
                              style: TextStyle(
                                color: isProbing && detector.manualChipSlug == null
                                    ? LiquidGlassTheme.accentCyanNav
                                    : LiquidGlassTheme.accentRiverOlive,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        LiquidGlassLens(
                          variant: LiquidGlassVariant.crystalOrb,
                          customBlur: 5.0,
                          borderRadius: BorderRadius.circular(10),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                          accentColor: LiquidGlassTheme.accentCyanNav,
                          child: Text(
                            releaseTag,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Inline Chip Variant Dropdown (Auto-Detected or Manual Override)
                    ChipVariantSelector(
                      isDisabled: _isFlashing,
                      compact: true,
                    ),
                    const SizedBox(height: 8),

                    // Inline Hardware Edition Switcher (Standard / 4" Touch / 7" Touch)
                    Builder(
                      builder: (ctx) {
                        final curTarget = ctx.watch<BoatProvider>().hardwareTarget;
                        return Row(
                          children: [
                            for (final entry in const [
                              (Esp32HardwareTarget.standard, 'Standard'),
                              (Esp32HardwareTarget.display4Inch, '4" Touch'),
                              (Esp32HardwareTarget.display7Inch, '7" Touch'),
                            ])
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: entry.$1 == Esp32HardwareTarget.display7Inch ? 0 : 6,
                                  ),
                                  child: LiquidGlassButton(
                                    height: 30,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    borderRadius: BorderRadius.circular(10),
                                    isSelected: curTarget == entry.$1,
                                    isDisabled: _isFlashing,
                                    activeColor: LiquidGlassTheme.accentCyanNav,
                                    onTap: _isFlashing
                                        ? null
                                        : () => ctx.read<BoatProvider>().setHardwareTarget(entry.$1),
                                    child: Center(
                                      child: Text(
                                        entry.$2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: curTarget == entry.$1 ? Colors.white : LiquidGlassTheme.textSecondary,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    DisplayProfileSelector(
                      isDisabled: _isFlashing,
                      compact: true,
                    ),
                    if (context.watch<BoatProvider>().hardwareTarget == Esp32HardwareTarget.display4Inch)
                      const SizedBox(height: 8),

                    // Inline Editable Boat Name Glass Field
                    LiquidGlassInput(
                      controller: _boatNameCtrl,
                      label: 'Boat Name',
                      readOnly: _isFlashing,
                      onChanged: (v) => context.read<BoatProvider>().setBoatName(v),
                      trailing: const Icon(
                        Icons.directions_boat_rounded,
                        size: 16,
                        color: LiquidGlassTheme.accentCyanNav,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Lower Body: Connected Confirmation | Flashing Progress | Error + RETRY FLASH | Rollback Picker | 3 Action Buttons
                    if (_isConnectedDone) ...[
                      LiquidGlassLens(
                        variant: LiquidGlassVariant.crystalOrb,
                        customBlur: 5.0,
                        borderRadius: BorderRadius.circular(14),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        accentColor: LiquidGlassTheme.accentRiverOlive,
                        tintColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              color: LiquidGlassTheme.accentRiverOlive,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'CONNECTED TO ${_connectedBoatName.toUpperCase()}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (_isFlashing) ...[
                      LiquidGlassProgressBar(
                        value: _progress,
                        height: 8,
                        activeColor: LiquidGlassTheme.accentRiverOlive,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _stepText,
                              style: LiquidGlassTheme.body.copyWith(color: Colors.white, fontSize: 11.5),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${(_progress * 100).round()}%',
                            style: LiquidGlassTheme.telemetryReadout.copyWith(
                              color: LiquidGlassTheme.accentCyanNav,
                            ),
                          ),
                        ],
                      ),
                    ] else if (_errorText != null) ...[
                      LiquidGlassLens(
                        variant: LiquidGlassVariant.recessedWell,
                        borderRadius: BorderRadius.circular(14),
                        padding: const EdgeInsets.all(10),
                        accentColor: LiquidGlassTheme.accentCoralDanger,
                        tintColor: LiquidGlassTheme.accentCoralDanger.withOpacity(0.18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: LiquidGlassTheme.accentCoralDanger,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorText!,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: LiquidGlassButton(
                                    height: 36,
                                    borderRadius: BorderRadius.circular(10),
                                    borderColor: LiquidGlassTheme.accentCyanNav,
                                    backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.24),
                                    onTap: () => _executeAction(
                                      _lastAction ?? _UsbPopupAction.updateFirmware,
                                      overrideRelease: _lastTargetRelease,
                                    ),
                                    child: const Text(
                                      'RETRY FLASH',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                LiquidGlassButton(
                                  height: 36,
                                  borderRadius: BorderRadius.circular(10),
                                  borderColor: Colors.white30,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  onTap: () => setState(() {
                                    _errorText = null;
                                    _isLogExpanded = false;
                                  }),
                                  child: const Text(
                                    'BACK',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_logs.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  LiquidGlassButton(
                                    height: 36,
                                    borderRadius: BorderRadius.circular(10),
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
                                    child: Text(
                                      _isLogExpanded ? 'HIDE' : 'LOG',
                                      style: LiquidGlassTheme.buttonLabel.copyWith(fontSize: 10.5),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_isLogExpanded && _logs.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              LiquidGlassLens(
                                variant: LiquidGlassVariant.recessedWell,
                                borderRadius: BorderRadius.circular(10),
                                padding: const EdgeInsets.all(8),
                                height: 92,
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    _logs.join('\n'),
                                    style: const TextStyle(
                                      color: LiquidGlassTheme.textSecondary,
                                      fontSize: 10,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else if (_showRollbackPicker) ...[
                      _buildRollbackVersionPicker(detector.effectiveChipSlug),
                    ] else ...[
                      _buildThreeActionButtons(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (isPhone) {
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(left: 12, right: 12, top: mq.padding.top + 104),
          child: SizedBox(width: double.infinity, child: card),
        ),
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.only(left: 16, top: mq.padding.top + 86),
        child: SizedBox(width: 356, child: card),
      ),
    );
  }

  Widget _buildRollbackVersionPicker(String chipSlug) {
    final candidates = _buildRollbackCandidates();
    return LiquidGlassLens(
      variant: LiquidGlassVariant.recessedWell,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.all(10),
      accentColor: Colors.white24,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history_rounded, size: 15, color: LiquidGlassTheme.accentAmberWarn),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'SELECT OLDER VERSION (${chipSlug.toUpperCase()})',
                  style: LiquidGlassTheme.sectionHeader,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LiquidGlassButton(
                height: 28,
                borderRadius: BorderRadius.circular(8),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                onTap: () => setState(() => _showRollbackPicker = false),
                child: const Text(
                  'BACK',
                  style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 168),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(),
              itemCount: candidates.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final rel = candidates[idx];
                final isOffline = _cachedTags.contains(rel.tagName);
                final hasRemoteBin = rel.factoryAssetForVariant(chipSlug) != null;
                return LiquidGlassButton(
                  height: 40,
                  borderRadius: BorderRadius.circular(10),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  borderColor: isOffline
                      ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.75)
                      : Colors.white24,
                  backgroundColor: isOffline
                      ? LiquidGlassTheme.accentRiverOlive.withOpacity(0.14)
                      : Colors.white.withOpacity(0.05),
                  onTap: () => _executeAction(
                    _UsbPopupAction.rollbackFirmware,
                    overrideRelease: rel,
                  ),
                  child: Row(
                    children: [
                      Text(
                        rel.tagName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          rel.name,
                          style: const TextStyle(
                            color: LiquidGlassTheme.textSecondary,
                            fontSize: 10.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isOffline) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: LiquidGlassTheme.accentRiverOlive,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'OFFLINE READY',
                          style: TextStyle(
                            color: LiquidGlassTheme.accentRiverOlive,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ] else if (!hasRemoteBin && rel.assets.isNotEmpty) ...[
                        const Text(
                          'NO BIN',
                          style: TextStyle(
                            color: LiquidGlassTheme.accentCoralDanger,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThreeActionButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Button 1: UPDATE FIRMWARE (Primary Sky-Cyan / Emerald Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.24),
          borderColor: LiquidGlassTheme.accentCyanNav,
          onTap: () => _executeAction(_UsbPopupAction.updateFirmware),
          child: const Row(
            children: [
              Icon(Icons.system_update_alt_rounded, size: 17, color: LiquidGlassTheme.accentCyanNav),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'UPDATE FIRMWARE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'KEEP SETTINGS',
                style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Button 2: REINSTALL (Secondary Emerald Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
          borderColor: LiquidGlassTheme.accentRiverOlive,
          onTap: () => _executeAction(_UsbPopupAction.reinstallFirmware),
          child: const Row(
            children: [
              Icon(Icons.replay_circle_filled_rounded, size: 17, color: LiquidGlassTheme.accentRiverOlive),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'REINSTALL',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'CLEAN 0x0',
                style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Button 3: USE OLDER CODE (ROLLBACK) (Neutral Crystal Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          borderColor: Colors.white38,
          onTap: () async {
            await _refreshCachedTags();
            if (mounted) {
              setState(() => _showRollbackPicker = true);
            }
          },
          child: const Row(
            children: [
              Icon(Icons.history_rounded, size: 17, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'USE OLDER CODE (ROLLBACK)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: LiquidGlassTheme.textSecondary),
            ],
          ),
        ),
      ],
    );
  }
}
