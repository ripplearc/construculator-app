import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../utils/calculator_test_harness.dart';

void main() {
  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  Finder bigValueOf(String text, ThemeData theme) {
    final fontSize = theme
        .extension<AppTypographyExtension>()
        ?.headlineLargeSemiBold
        .fontSize;
    return find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          widget.data == text &&
          widget.style?.fontSize == fontSize,
    );
  }

  testWidgets('CA-1444: 3 Yards × 2 Yards = answers in yards, 6yd² on the '
      'value row, and the strip still offers it in feet, 54ft², as every '
      'length in it is in yards (product manager decision of 6 November '
      '2026; Q54)', (tester) async {
    await pumpPage(tester);
    for (final key in const [
      'calc_key_three',
      'calc_key_yards',
      'calc_key_multiply',
      'calc_key_two',
      'calc_key_yards',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();

    expect(bigValueOf('6yd²', CoreTheme.light()), findsOneWidget);
    expect(find.text('54ft²'), findsOneWidget);
  });
}
