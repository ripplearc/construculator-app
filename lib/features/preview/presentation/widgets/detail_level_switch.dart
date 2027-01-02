import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The three-button switch that sets how much detail the client gets, and the
/// line under it that says what the chosen level sends.
class DetailLevelSwitch extends StatelessWidget {
  static const List<EstimateDetailLevel> _levels = [
    EstimateDetailLevel.detailed,
    EstimateDetailLevel.summary,
    EstimateDetailLevel.quantities,
  ];

  /// Key of the line under the switch.
  static const lineKey = Key('preview_level_line');

  /// Key of the segment for [level].
  static Key segmentKey(EstimateDetailLevel level) =>
      CoreSelectButton.tapTargetKey(_levels.indexOf(level));

  /// The level that is chosen.
  final EstimateDetailLevel level;

  /// The first word of the name under Prepared for, or null while none is set.
  final String? recipientFirstName;

  /// Called with the level the user taps.
  final ValueChanged<EstimateDetailLevel> onChanged;

  /// Creates the switch.
  const DetailLevelSwitch({
    super.key,
    required this.level,
    required this.recipientFirstName,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // TODO: [CA-1617] Report the options as a radio group, and draw them across the full width, with CoreSelectButton's groupSemanticsLabel and fullWidth. https://ripplearc.youtrack.cloud/issue/CA-1617
        Semantics(
          container: true,
          label: l10n.previewLevelSwitchLabel,
          child: CoreSelectButton(
            tabs: [
              l10n.previewLevelDetailed,
              l10n.previewLevelSummary,
              l10n.previewLevelQuantities,
            ],
            selectedIndex: _levels.indexOf(level),
            onChanged: (index) => onChanged(_levels[index]),
          ),
        ),
        const SizedBox(height: CoreSpacing.space2),
        Text(
          _lineFor(context),
          key: lineKey,
          style: context.textTheme.bodyMediumRegular.copyWith(
            color: context.colorTheme.textBody,
          ),
        ),
      ],
    );
  }

  String _lineFor(BuildContext context) {
    final l10n = context.l10n;
    final name = recipientFirstName;
    if (name == null) {
      return switch (level) {
        EstimateDetailLevel.detailed => l10n.previewLevelLineDetailedUnnamed,
        EstimateDetailLevel.summary => l10n.previewLevelLineSummaryUnnamed,
        EstimateDetailLevel.quantities =>
          l10n.previewLevelLineQuantitiesUnnamed,
      };
    }
    return switch (level) {
      EstimateDetailLevel.detailed => l10n.previewLevelLineDetailedNamed(name),
      EstimateDetailLevel.summary => l10n.previewLevelLineSummaryNamed(name),
      EstimateDetailLevel.quantities => l10n.previewLevelLineQuantitiesNamed(
        name,
      ),
    };
  }
}
