import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/board_detector_service.dart';
import '../services/github_release_service.dart';
import 'liquid_glass.dart';

/// Compact inline Water-Droplet Liquid Glass selector for ESP32 chip variants.
/// Displays auto-detected state (e.g. `ESP32-S3 (Auto-Detected)` or
/// `Auto-Detect Failed — Select Chip`) and expands an inline recessed-glass
/// override list (`Auto-Detect`, `esp32s3`, `esp32`, `esp32c3`, `esp32s2`, `esp32c6`).
class ChipVariantSelector extends StatefulWidget {
  final bool isDisabled;
  final bool compact;
  final ValueChanged<String?>? onChanged;

  const ChipVariantSelector({
    super.key,
    this.isDisabled = false,
    this.compact = false,
    this.onChanged,
  });

  @override
  State<ChipVariantSelector> createState() => _ChipVariantSelectorState();
}

class _ChipVariantSelectorState extends State<ChipVariantSelector> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final detector = BoardDetectorService.instance;
    return AnimatedBuilder(
      animation: Listenable.merge([
        detector.detectedBoardNotifier,
        detector.wifiBoardNotifier,
        detector.isProbingNotifier,
        detector.probeErrorNotifier,
        detector.manualChipSlugNotifier,
      ]),
      builder: (context, _) {
        final manualSlug = detector.manualChipSlug;
        final isFailed = detector.isAutoDetectFailed && manualSlug == null;
        final isProbing = detector.isProbing && manualSlug == null;
        final summary = detector.chipSelectorSummary;
        final Color accent = isFailed
            ? LiquidGlassTheme.accentAmberWarn
            : (manualSlug != null || isProbing
                ? LiquidGlassTheme.accentCyanNav
                : LiquidGlassTheme.accentRiverOlive);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LiquidGlassButton(
              height: widget.compact ? 36 : 40,
              borderRadius: BorderRadius.circular(11),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              borderColor: accent.withOpacity(0.75),
              backgroundColor: accent.withOpacity(0.14),
              isDisabled: widget.isDisabled,
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Row(
                children: [
                  Icon(
                    isFailed ? Icons.warning_amber_rounded : Icons.memory_rounded,
                    size: 15,
                    color: accent,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    'Chip Variant:',
                    style: TextStyle(
                      color: LiquidGlassTheme.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      summary,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: widget.compact ? 11 : 11.5,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    _isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 17,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: (!_isExpanded || widget.isDisabled)
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LiquidGlassLens(
                        variant: LiquidGlassVariant.recessedWell,
                        borderRadius: BorderRadius.circular(12),
                        padding: const EdgeInsets.all(6),
                        accentColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.45),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: BoardDetectorService.chipSelectorOptions.map((opt) {
                            final isSelected = manualSlug == opt.slug;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: LiquidGlassButton(
                                height: 32,
                                borderRadius: BorderRadius.circular(9),
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                                isSelected: isSelected,
                                activeColor: opt.slug == null
                                    ? LiquidGlassTheme.accentRiverOlive
                                    : LiquidGlassTheme.accentCyanNav,
                                onTap: () {
                                  detector.setManualChipOverride(opt.slug);
                                  setState(() => _isExpanded = false);
                                  widget.onChanged?.call(opt.slug);
                                },
                                child: Row(
                                  children: [
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      size: 13,
                                      color: isSelected
                                          ? LiquidGlassTheme.accentRiverOlive
                                          : Colors.white54,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        opt.label,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : LiquidGlassTheme.textSecondary,
                                          fontSize: 11,
                                          fontWeight: isSelected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      opt.badge,
                                      style: const TextStyle(
                                        color: LiquidGlassTheme.accentCyanNav,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Compact inline Water-Droplet Liquid Glass selector for 4-inch Display Board Drivers.
/// Allows `Auto-Detect (I2C Probe)` or explicit override (`4848S040`, `Waveshare`,
/// `Makerfabs`, `WT32-SC01 Plus`, `SPI ST7796S`).
class DisplayProfileSelector extends StatefulWidget {
  final bool isDisabled;
  final bool compact;

  const DisplayProfileSelector({
    super.key,
    this.isDisabled = false,
    this.compact = false,
  });

  @override
  State<DisplayProfileSelector> createState() => _DisplayProfileSelectorState();
}

class _DisplayProfileSelectorState extends State<DisplayProfileSelector> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final boat = context.watch<BoatProvider>();
    if (boat.hardwareTarget != Esp32HardwareTarget.display4Inch) {
      return const SizedBox.shrink();
    }

    final current = boat.displayProfile;
    final liveDriver = boat.hasLiveFeed &&
            boat.telemetry.displayDriver != 'none' &&
            boat.telemetry.displayDriver.trim().isNotEmpty
        ? boat.telemetry.displayDriver
        : null;
    final String summary = current == Esp32DisplayProfile.auto
        ? (liveDriver != null ? 'Auto ($liveDriver)' : 'Auto-Detect (I2C Probe)')
        : current.label;
    final Color accent = current == Esp32DisplayProfile.auto
        ? LiquidGlassTheme.accentRiverOlive
        : LiquidGlassTheme.accentCyanNav;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiquidGlassButton(
          height: widget.compact ? 36 : 40,
          borderRadius: BorderRadius.circular(11),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          borderColor: accent.withOpacity(0.75),
          backgroundColor: accent.withOpacity(0.14),
          isDisabled: widget.isDisabled,
          tooltip: 'Select 4-inch Display Driver (Auto-Detect or manual hardware board)',
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Row(
            children: [
              Icon(Icons.tv_rounded, size: 15, color: accent),
              const SizedBox(width: 7),
              const Text(
                '4" Display:',
                style: TextStyle(
                  color: LiquidGlassTheme.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  summary,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: widget.compact ? 11 : 11.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                _isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 17,
                color: Colors.white70,
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: (!_isExpanded || widget.isDisabled)
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: LiquidGlassLens(
                    variant: LiquidGlassVariant.recessedWell,
                    borderRadius: BorderRadius.circular(12),
                    padding: const EdgeInsets.all(6),
                    accentColor: LiquidGlassTheme.accentCyanNav.withOpacity(0.45),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: Esp32DisplayProfile.values.map((prof) {
                        final isSelected = current == prof;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: LiquidGlassButton(
                            height: 32,
                            borderRadius: BorderRadius.circular(9),
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                            isSelected: isSelected,
                            activeColor: prof == Esp32DisplayProfile.auto
                                ? LiquidGlassTheme.accentRiverOlive
                                : LiquidGlassTheme.accentCyanNav,
                            onTap: () {
                              boat.setDisplayProfile(prof);
                              setState(() => _isExpanded = false);
                            },
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 13,
                                  color: isSelected
                                      ? LiquidGlassTheme.accentRiverOlive
                                      : Colors.white54,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    prof.label,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : LiquidGlassTheme.textSecondary,
                                      fontSize: 11,
                                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  prof.badge,
                                  style: const TextStyle(
                                    color: LiquidGlassTheme.accentCyanNav,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
