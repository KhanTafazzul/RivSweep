import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/boat_provider.dart';
import '../services/board_detector_service.dart';
import '../services/github_release_service.dart';
import '../theme/rivsweep_theme.dart';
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
    final p = RivSweepTheme.of(context);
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
        final summary = detector.chipSelectorSummary;
        // F3: Chip Variant uses neutral styling (amber icon only if auto-detect failed).
        final Color iconColor = isFailed ? p.warnAmberText : p.textSecondary;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LiquidGlassButton(
              height: widget.compact ? 40 : 44,
              borderRadius: BorderRadius.circular(11),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              borderColor: isFailed ? p.warnAmber.withOpacity(0.7) : p.rimLightEdge,
              backgroundColor: p.neutralGreyFill,
              isDisabled: widget.isDisabled,
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Row(
                children: [
                  Icon(
                    isFailed ? Icons.warning_amber_rounded : Icons.memory_rounded,
                    size: 16,
                    color: iconColor,
                  ),
                  const SizedBox(width: 8),
                  Text('Chip Variant:', style: p.secondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      summary,
                      style: p.pill.copyWith(color: p.textPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    _isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 18,
                    color: p.textSecondary,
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
                        accentColor: p.rimLightEdge,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: BoardDetectorService.chipSelectorOptions.map((opt) {
                            final isSelected = manualSlug == opt.slug;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: LiquidGlassButton(
                                height: 36,
                                borderRadius: BorderRadius.circular(9),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                isSelected: isSelected,
                                activeColor: p.infoBlue,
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
                                      size: 15,
                                      color: isSelected ? p.infoBlueText : p.textMuted,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        opt.label,
                                        style: p.secondary.copyWith(
                                          color: isSelected ? p.textPrimary : p.textSecondary,
                                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      opt.badge,
                                      style: p.headerLabel.copyWith(
                                        color: p.textSecondary,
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
    final p = RivSweepTheme.of(context);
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiquidGlassButton(
          height: widget.compact ? 40 : 44,
          borderRadius: BorderRadius.circular(11),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          borderColor: p.rimLightEdge,
          backgroundColor: p.neutralGreyFill,
          isDisabled: widget.isDisabled,
          tooltip: 'Select 4-inch Display Driver (Auto-Detect or manual hardware board)',
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Row(
            children: [
              Icon(Icons.tv_rounded, size: 16, color: p.textSecondary),
              const SizedBox(width: 8),
              Text('4" Display:', style: p.secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  summary,
                  style: p.pill.copyWith(color: p.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                _isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 18,
                color: p.textSecondary,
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
                    accentColor: p.rimLightEdge,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: Esp32DisplayProfile.values.map((prof) {
                        final isSelected = current == prof;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: LiquidGlassButton(
                            height: 36,
                            borderRadius: BorderRadius.circular(9),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            isSelected: isSelected,
                            activeColor: p.infoBlue,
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
                                  size: 15,
                                  color: isSelected ? p.infoBlueText : p.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    prof.label,
                                    style: p.secondary.copyWith(
                                      color: isSelected ? p.textPrimary : p.textSecondary,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  prof.badge,
                                  style: p.headerLabel.copyWith(
                                    color: p.textSecondary,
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
                ),
        ),
      ],
    );
  }
}
