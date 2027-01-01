import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/screenshot/font_loader.dart';

/// The a11y test of the markup form cannot check the contrast of its text
/// (see CA-1696), so the colour pairs the form prints text in are checked here
/// against the 4.5:1 minimum, in both themes.
void main() {
  const minimumRatio = 4.5;

  double ratio(Color text, Color background) {
    final lighter = max(text.computeLuminance(), background.computeLuminance());
    final darker = min(text.computeLuminance(), background.computeLuminance());
    return (lighter + 0.05) / (darker + 0.05);
  }

  final themes = {'light': createTestTheme(), 'dark': createTestThemeDark()};

  for (final entry in themes.entries) {
    group('${entry.key} theme', () {
      final colors = entry.value.extension<AppColorsExtension>()!;
      final pairs = <String, (Color, Color)>{
        'value on the page': (colors.textDark, colors.pageBackground),
        'label on the page': (colors.textBody, colors.pageBackground),
        'title on the page': (colors.textHeadline, colors.pageBackground),
        'total on its box': (colors.textLink, colors.backgroundBlueLight),
        'cost line on its box': (colors.textBody, colors.backgroundBlueLight),
        'value on the focused field': (
          colors.textDark,
          colors.backgroundBlueLight,
        ),
        'name on the focused field': (
          colors.textHeadline,
          colors.backgroundBlueLight,
        ),
      };

      pairs.forEach((name, pair) {
        test('$name meets 4.5:1', () {
          expect(ratio(pair.$1, pair.$2), greaterThanOrEqualTo(minimumRatio));
        });
      });
    });
  }
}
