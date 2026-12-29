import 'dart:math' as math;

import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// How the display makes room for an answer and the pills under it, so that
/// both are in view together (decision tree rows 840 and 842). When they do
/// not fit, the display gives up one thing after another and stops as soon
/// as they do: the tape shows its newest line alone, then the title row
/// hides, then the display scrolls.
///
/// It is worked out from the room the page leaves the display and the size of
/// the text, never from a list of phones. The rows also ask for lower keys
/// before the title hides; [CoreKeyboard] takes no key height yet, so the
/// keys keep theirs.
// TODO: [CA-1743] Make the keys lower before the title hides, and put a
// second pill that does not fit on a new line, 8 dp below, once CoreUI allows
// both. At 360 x 640 the pills are not in view in full before that.
// https://ripplearc.youtrack.cloud/issue/CA-1743
class CalculatorDisplayFit extends Equatable {
  /// Whether the tape shows its newest line alone.
  final bool showsOnlyNewestLine;

  /// Whether the title row over the answer hides.
  final bool hidesTitle;

  /// Whether the answer and its pills still need more room than there is, so
  /// the display scrolls.
  final bool scrolls;

  /// How far the display starts scrolled: as far as the pills need, and never
  /// past the top of the answer.
  final double scrollOffset;

  /// The least height the display takes, so that nothing of it is cut.
  final double minHeight;

  /// The display as it is while nothing under the answer needs room.
  static const CalculatorDisplayFit unchanged = CalculatorDisplayFit._();

  const CalculatorDisplayFit._({
    this.showsOnlyNewestLine = false,
    this.hidesTitle = false,
    this.scrolls = false,
    this.scrollOffset = 0,
    this.minHeight = 0,
  });

  /// The fit of the answer [value] under [title], over one row of pills, in a
  /// display [width] wide that has [room] of height.
  factory CalculatorDisplayFit.of(
    BuildContext context, {
    required double width,
    required double room,
    required String title,
    required String value,
  }) {
    final typography = context.textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double lineOf(TextStyle style) =>
        scaler.scale(style.fontSize ?? 0) * (style.height ?? 1);
    double textHeight(String text, TextStyle style, {int? maxLines}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: maxLines,
      )..layout(maxWidth: math.max(0, width - 2 * _sidePadding));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final newestLine = math.max(
      _closeIconSize,
      chipHeight(context) + 2 * _tapePadding,
    );
    final titleRow = textHeight(
      title,
      typography.titleMediumSemiBold,
      maxLines: _titleLines,
    );
    final answerAndPills =
        textHeight(value, typography.headlineLargeSemiBold) +
        math.max(_pillTapArea, lineOf(typography.bodySmallSemiBold));

    const aroundTape = CoreSpacing.space3 + CoreSpacing.space1;
    const wholeTape = _twoLinesOfTape + 2 * _tapePadding;
    final whole = aroundTape + wholeTape + titleRow + answerAndPills;
    if (whole <= room) return CalculatorDisplayFit._(minHeight: whole);
    final oneLine = aroundTape + newestLine + titleRow + answerAndPills;
    if (oneLine <= room) {
      return CalculatorDisplayFit._(
        showsOnlyNewestLine: true,
        minHeight: oneLine,
      );
    }
    final untitled = aroundTape + newestLine + answerAndPills;
    return CalculatorDisplayFit._(
      showsOnlyNewestLine: true,
      hidesTitle: true,
      scrolls: untitled > room,
      scrollOffset: (untitled - room).clamp(0, aroundTape + newestLine),
      minHeight: untitled,
    );
  }

  /// The height of a chip on one line of the tape at the reader's text size.
  static double chipHeight(BuildContext context) {
    final style = context.textTheme.bodyMediumSemiBold;
    return MediaQuery.textScalerOf(context).scale(style.fontSize ?? 0) *
            (style.height ?? 1) +
        2 * (CoreSpacing.space1 + _chipBorder);
  }

  static const double _sidePadding = CoreSpacing.space4;
  static const double _tapePadding = CoreSpacing.space1;
  static const double _twoLinesOfTape = 68;
  static const double _closeIconBorder = 1.5;
  static const double _closeIconSize =
      CoreSpacing.space10 + 2 * _closeIconBorder;
  static const double _pillTapArea = CoreSpacing.space12;
  static const double _chipBorder = 1;
  static const int _titleLines = 2;

  @override
  List<Object?> get props => [
    showsOnlyNewestLine,
    hidesTitle,
    scrolls,
    scrollOffset,
    minHeight,
  ];
}
