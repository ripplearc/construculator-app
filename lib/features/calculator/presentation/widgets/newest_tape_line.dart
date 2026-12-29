import 'package:construculator/features/calculator/presentation/widgets/calculator_display_fit.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The newest line of the tape alone, for a display with no room for two
/// (decision tree row 840). [CoreDisplayArea] takes chips only and always
/// shows two lines of them, so the line stands in for the chips as one chip.
class NewestTapeLine extends CoreCalculatorChip {
  /// The whole tape, of which the last line shows.
  final List<CoreCalculatorChip> chips;

  /// The last line of [chips].
  const NewestTapeLine({super.key, required this.chips})
    : super(type: CoreCalculatorChipType.result);

  /// What [CoreDisplayArea.chipsList] takes to show the last line of [chips].
  ///
  /// The empty chips after the line keep the first swipe on the display for
  /// the lines that do not show: it opens the whole tape only for a list of
  /// more than five.
  static List<CoreCalculatorChip> of(List<CoreCalculatorChip> chips) =>
      chips.isEmpty
      ? chips
      : [
          NewestTapeLine(chips: chips),
          for (var index = 0; index < _emptyChips; index++) const _EmptyChip(),
        ];

  static const int _emptyChips = 5;
  static const double _gap = CoreSpacing.space2;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: constraints.maxWidth - _emptyChips * _gap,
        maxHeight: CalculatorDisplayFit.chipHeight(context),
      ),
      child: SingleChildScrollView(
        reverse: true,
        physics: const NeverScrollableScrollPhysics(),
        child: Wrap(spacing: _gap, runSpacing: _gap, children: chips),
      ),
    ),
  );
}

class _EmptyChip extends CoreCalculatorChip {
  const _EmptyChip() : super(type: CoreCalculatorChipType.result);

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
