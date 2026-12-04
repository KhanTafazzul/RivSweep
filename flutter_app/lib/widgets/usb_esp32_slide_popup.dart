import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/board_detector_service.dart';
import '../services/github_release_service.dart';
import '../services/usb_flash_service.dart';
import 'liquid_glass.dart';

enum _UsbPopupAction {
  newFirmware,
  updateFirmware,
  reuploadFirmware,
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
  String? _dismissedSignature;
  int _lastSeenHotPlugSeq = 0;

  bool _isVisible = false;
  bool _isFlashing = false;
  bool _isConnectedDone = false;
  bool _isLogExpanded = false;
  double _progress = 0.0;
  String _stepText = '';
  String? _errorText;
  String _connectedBoatName = '';
  final List<String> _logs = [];
  _UsbPopupAction? _lastAction;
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
    _loadReleases();

    // Evaluate immediately in case USB was already plugged on launch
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
    _slideCtrl.dispose();
    _boatNameCtrl.dispose();
    super.dispose();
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
      // Unplugged -> slide out automatically
      _dismissedSignature = null;
      _hidePopup();
      return;
    }

    if (seq != _lastSeenHotPlugSeq) {
      _lastSeenHotPlugSeq = seq;
      // New plug / hot-swap resets manual dismiss
      _dismissedSignature = null;
    }

    if (_dismissedSignature == sig) {
      return;
    }

    if (_releases.isEmpty) {
      unawaited(_loadReleases());
    }

    if (!_isVisible) {
      setState(() {
        _isVisible = true;
        _isConnectedDone = false;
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
      if (mounted && (_slideCtrl.isDismissed || _dismissedSignature != null || _currentSignature(UsbFlashService.instance.activePortNotifier.value, BoardDetectorService.instance.detectedBoardNotifier.value) == null)) {
        setState(() {
          _isVisible = false;
          _isFlashing = false;
          _isConnectedDone = false;
          _errorText = null;
          _progress = 0.0;
          _stepText = '';
          _logs.clear();
        });
      }
    });
  }

  Future<void> _executeAction(_UsbPopupAction action) async {
    final boat = context.read<BoatProvider>();
    final port = UsbFlashService.instance.activePortNotifier.value;
    var board = BoardDetectorService.instance.detectedBoardNotifier.value;
    final comPort = board?.comPort ?? port?.port;
    if (comPort == null || comPort.isEmpty) return;

    if (_releases.isEmpty) {
      _releases = GithubReleaseService.instance.releases;
      if (_releases.isNotEmpty) {
        _latestRelease = _releases.first;
      } else if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
        setState(() {
          _isFlashing = true;
          _isConnectedDone = false;
          _errorText = null;
          _progress = 0.03;
          _stepText = '1/3 Preparing release catalog...';
        });
        await _loadReleases().timeout(const Duration(seconds: 2), onTimeout: () {});
      }
    }
    if (!mounted) return;
    final release = _latestRelease ??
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

    if (board == null || !board.isProbedFromEsptool) {
      setState(() {
        _isFlashing = true;
        _isConnectedDone = false;
        _errorText = null;
        _progress = 0.04;
        _stepText = '1/3 Detecting exact board variant on $comPort...';
        _logs.clear();
      });
      board = await BoardDetectorService.instance.probeBoardVariant(comPort, portInfo: port) ?? board;
    }

    final variantSlug = board?.chipVariantSlug ?? 'esp32';
    final variantLabel = board?.displayModelLabel ?? 'ESP32';
    final preferOfflineOnly = action == _UsbPopupAction.reuploadFirmware;
    final preserveExistingNvs = action == _UsbPopupAction.updateFirmware;

    setState(() {
      _lastAction = action;
      _isFlashing = true;
      _isConnectedDone = false;
      _errorText = null;
      _progress = 0.06;
      _stepText = '1/3 Preparing $variantLabel binary...';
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
              _stepText = '2/3 Flashing via USB $comPort...';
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
        _isFlashing = false;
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
    setState(() {
      _isFlashing = false;
      _isConnectedDone = true;
      _progress = 1.0;
      _connectedBoatName = typedName;
      _stepText = 'CONNECTED TO ${typedName.toUpperCase()}';
    });

    _autoDismissTimer?.cancel();
    _autoDismissTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        _hidePopup(manualDismiss: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Keep popup off the tiny 460x300 Windows desktop boot splash window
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
    final releaseTag = _latestRelease?.tagName ?? 'v1.2.0';
    final hwBadge = isProbing
        ? 'DETECTING ESP32 BOARD VARIANT ON $comPort...'
        : (board != null ? board.compactBadgeLabel : 'ESP32 • $comPort');

    final card = SlideTransition(
      position: _slideOffset,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Material(
          type: MaterialType.transparency,
          child: LiquidGlassLens(
            variant: LiquidGlassVariant.frostedSheet,
            borderRadius: BorderRadius.circular(24),
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Glowing Green Dot + Title + Close X Orb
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
                    const Expanded(
                      child: Text(
                        'ESP32 BOARD DETECTED',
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
                        borderRadius: BorderRadius.circular(10),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        accentColor: isProbing
                            ? LiquidGlassTheme.accentCyanNav
                            : LiquidGlassTheme.accentRiverOlive,
                        child: Text(
                          hwBadge,
                          style: TextStyle(
                            color: isProbing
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
                const SizedBox(height: 10),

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

                // Lower Body: Connected Confirmation | Flashing Progress | Error Banner | 3 Action Buttons
                if (_isConnectedDone) ...[
                  LiquidGlassLens(
                    variant: LiquidGlassVariant.crystalOrb,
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
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: LiquidGlassButton(
                                height: 34,
                                borderRadius: BorderRadius.circular(10),
                                borderColor: LiquidGlassTheme.accentCyanNav,
                                backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.20),
                                onTap: () => _executeAction(_lastAction ?? _UsbPopupAction.newFirmware),
                                child: const Text('Retry', style: LiquidGlassTheme.buttonLabel),
                              ),
                            ),
                            if (_logs.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              LiquidGlassButton(
                                height: 34,
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _isLogExpanded = !_isLogExpanded),
                                child: Text(
                                  _isLogExpanded ? 'Hide Log' : 'Show Log',
                                  style: LiquidGlassTheme.buttonLabel.copyWith(fontSize: 11),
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
                  const SizedBox(height: 10),
                  _buildThreeActionButtons(),
                ] else ...[
                  _buildThreeActionButtons(),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (isPhone) {
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 12, top: 76),
          child: SizedBox(width: double.infinity, child: card),
        ),
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, top: 82),
        child: SizedBox(width: 348, child: card),
      ),
    );
  }

  Widget _buildThreeActionButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Button 1: NEW FIRMWARE (Sky-Cyan / Emerald Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          backgroundColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.24),
          borderColor: LiquidGlassTheme.accentCyanNav,
          onTap: () => _executeAction(_UsbPopupAction.newFirmware),
          child: const Row(
            children: [
              Icon(Icons.auto_fix_high_rounded, size: 17, color: LiquidGlassTheme.accentCyanNav),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'NEW FIRMWARE',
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
                'CLEAN INSTALL',
                style: TextStyle(color: LiquidGlassTheme.accentCyanNav, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Button 2: UPDATE FIRMWARE (Secondary Emerald Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          backgroundColor: LiquidGlassTheme.accentRiverOlive.withOpacity(0.22),
          borderColor: LiquidGlassTheme.accentRiverOlive,
          onTap: () => _executeAction(_UsbPopupAction.updateFirmware),
          child: const Row(
            children: [
              Icon(Icons.system_update_alt_rounded, size: 17, color: LiquidGlassTheme.accentRiverOlive),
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
                style: TextStyle(color: LiquidGlassTheme.accentRiverOlive, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Button 3: RE-UPLOAD FIRMWARE (Neutral Crystal Glass Tint)
        LiquidGlassButton(
          height: 46,
          width: double.infinity,
          borderRadius: BorderRadius.circular(13),
          borderColor: Colors.white38,
          onTap: () => _executeAction(_UsbPopupAction.reuploadFirmware),
          child: const Row(
            children: [
              Icon(Icons.replay_circle_filled_rounded, size: 17, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'RE-UPLOAD FIRMWARE',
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
                'CACHED BIN',
                style: TextStyle(color: LiquidGlassTheme.textSecondary, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
