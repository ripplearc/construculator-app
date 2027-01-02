import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// Adds a light and a dark test that the sheet [open] shows is drawn in
/// CoreUI's page background, and that this is the colour the storyboard gives
/// `--background-page-bg`.
void testSheetFillInEachTheme(
  String sheet,
  Future<void> Function(WidgetTester tester, ThemeData theme) open,
) {
  for (final (look, theme, storyboardFill) in [
    ('white in the light theme', CoreTheme.light(), 0xFFFFFFFF),
    ('dark grey in the dark theme', CoreTheme.dark(), 0xFF101828),
  ]) {
    testWidgets('$sheet is $look', (tester) async {
      await open(tester, theme);

      final fill = theme.coreColors.pageBackground;
      expect(fill.toARGB32(), storyboardFill);
      expect(find.byType(BottomSheet), paints..rrect(color: fill));
    });
  }
}
