import 'dart:math' as math;

import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/widgets.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// Where the parts of a markup field go: the name with its lines, the value
/// and the % and $ buttons.
///
/// All fields of a tab share one layout, picked by [MarkupFieldLayout.fitting].
enum MarkupFieldLayout {
  /// The name with its lines, the value and the buttons share one row.
  sideBySide,

  /// The name and the buttons share the first row. The lines and the value are
  /// below, at full width.
  stacked,

  /// Every part has its own row, the buttons under the name.
  buttonsUnderName;

  /// The widest value a field accepts.
  static const widestValue = r'$999999.99';

  /// The labels of the buttons that pick a percentage or an amount.
  static const kindLabels = ['%', r'$'];

  /// The space inside the border of a field.
  static const double padding = CoreSpacing.space3;

  /// The space between the lines and the value in one row.
  static const double valueGap = CoreSpacing.space2;

  /// The space before the buttons in one row.
  static const double buttonsGap = CoreSpacing.space3;

  /// The first layout, in the order they are declared, that breaks no word and
  /// no amount of any field in [fields] in a box that is [width] wide.
  ///
  /// Each field is given by its lines, the name first. The value is measured as
  /// [widestValue], so the layout stays while the user types.
  static MarkupFieldLayout fitting(
    BuildContext context, {
    required double width,
    required List<List<MarkupFieldLine>> fields,
  }) {
    final room = width - padding * 2;
    final buttons = buttonsGap + kindButtonsWidth(context);
    final value =
        valueGap +
        _widthOf(context, widestValue, context.textTheme.titleMediumSemiBold);
    final names = [for (final lines in fields) lines.first];
    final everyLine = [for (final lines in fields) ...lines];
    if (_widestWord(context, everyLine) + value + buttons <= room) {
      return sideBySide;
    }
    return _widestWord(context, names) + buttons <= room
        ? stacked
        : buttonsUnderName;
  }

  /// The width `CoreSelectButton` takes for [kindLabels].
  static double kindButtonsWidth(BuildContext context) {
    final style = context.textTheme.bodyMediumSemiBold;
    final segments = kindLabels
        .map(
          (label) => math.max(
            CoreSpacing.space12,
            _widthOf(context, label, style) + CoreSpacing.space4 * 2,
          ),
        )
        .reduce((sum, width) => sum + width);
    return segments + CoreSpacing.space1 * (kindLabels.length + 1);
  }

  static double _widestWord(
    BuildContext context,
    List<MarkupFieldLine> lines,
  ) => [
    for (final line in lines)
      for (final word in line.text.split(' '))
        _widthOf(context, word, line.style),
  ].reduce(math.max);

  static double _widthOf(BuildContext context, String text, TextStyle style) {
    final drawn = DefaultTextStyle.of(context).style
        .merge(style)
        .copyWith(
          fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
        );
    final painter = TextPainter(
      text: TextSpan(text: text, style: drawn),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble();
  }
}

/// One line of text beside the value of a markup field.
class MarkupFieldLine {
  /// The text of the line.
  final String text;

  /// The style the line is drawn and measured with.
  final TextStyle style;

  /// Creates a line.
  const MarkupFieldLine(this.text, this.style);
}
