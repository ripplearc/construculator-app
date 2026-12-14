import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/screenshot/font_loader.dart';

/// The pixel check of the Flutter contrast guideline reads sparse small text as
/// low contrast, so the colour pairs the Preview page prints text in are
/// checked here against the 4.5:1 minimum, in both themes.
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
        'headline text on the document': (
          colors.textHeadline,
          colors.pageBackground,
        ),
        'body text on the document': (colors.textBody, colors.pageBackground),
        'grey text on the document': (
          colors.textGrayMid,
          colors.pageBackground,
        ),
        'headline text on the client band': (
          colors.textHeadline,
          colors.backgroundGrayLight,
        ),
        'grey placeholder on the client band': (
          colors.textGrayMid,
          colors.backgroundGrayLight,
        ),
        'placeholder link on the document': (
          colors.textLink,
          colors.pageBackground,
        ),
        'placeholder link on the terms band': (
          colors.textLink,
          colors.backgroundGrayLight,
        ),
        'text on the Sent pill': (colors.textLink, colors.backgroundBlueLight),
        'text on the Quantities note': (
          colors.textHeadline,
          colors.backgroundBlueLight,
        ),
        'info icon on the Quantities note': (
          colors.textLink,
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
