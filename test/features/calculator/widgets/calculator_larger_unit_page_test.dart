import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

void main() {
  setUpAll(loadAppFontsAll);

  // A save with no profile signed in raises an error toast, whose timer
  // would outlive the test.
  setUp(CoreToast.disableTimers);

  tearDown(() {
    CoreToast.cleanup();
    CoreToast.enableTimers();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    FakeAppRouter? router,
    ThemeData? theme,
    FakeTradeStoresRepository? stores,
    FakeCalculationSessionRepository? history,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: router ?? FakeAppRouter(),
          calculatorBlocFactory: () =>
              calculatorBlocForTests(stores: stores, history: history),
        ),
      ),
    );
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

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  Future<void> pressKeys(WidgetTester tester, String keys) async {
    const names = {
      '0': 'zero',
      '1': 'one',
      '2': 'two',
      '5': 'five',
      '7': 'seven',
      '9': 'nine',
      '+': 'add',
      '−': 'subtract',
      '×': 'multiply',
      'ft': 'feet',
      'm': 'meter',
    };
    for (final key in keys.split(' ')) {
      if (key == '=') {
        await tester.tap(find.byKey(CoreResultButton.testKey));
        await tester.pump();
      } else {
        await press(tester, 'calc_key_${names[key] ?? key}');
      }
    }
    await settle(tester);
  }

  for (final (keys, value) in const [
    ('1 9 9 9 9 9 9 9 ft + 1 ft =', '6,666,666.67yd'),
    ('7 0 0 0 ft × 7 0 0 0 ft =', '1,124.8852acre'),
  ]) {
    testWidgets('$keys reads $value on the display, never Too large (CA-1571; '
        'decision tree rows 130 and 379)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await pressKeys(tester, keys);

      expect(bigValueOf(value, CoreTheme.light()), findsOneWidget);
      expect(find.text(l10n.calculatorErrorTooLarge), findsNothing);
      expect(find.text(l10n.calculatorValueTooLarge), findsNothing);
    });
  }

  testWidgets('9999999 m m m × 10 = is over the limit in m³, so the display '
      'reads "Too large" over "Over 19,999,999.99" (CA-1571; decision tree '
      'row 76)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    blocOf(tester).add(const CalculatorUnitSystemToggled());
    await settle(tester);
    CoreToast.cleanup();
    await settle(tester);
    await pressKeys(tester, '9 9 9 9 9 9 9 m m m × 1 0 =');

    expect(find.text(l10n.calculatorErrorTooLarge), findsWidgets);
    expect(
      bigValueOf(l10n.calculatorValueTooLarge, CoreTheme.light()),
      findsOneWidget,
    );
  });

  testWidgets('Length and Width of 9999999ft: no Area is offered, and the '
      'other two are (CA-1571; decision tree row 368)', (tester) async {
    await pumpPage(tester, size: const Size(800, 844));
    final l10n = l10nOf(tester);
    await pressKeys(tester, 'Length 9 9 9 9 9 9 9 ft Width 9 9 9 9 9 9 9 ft');
    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect(
      [for (final chip in strip.aiSuggestions!) '${chip.label}: ${chip.value}'],
      [
        '${l10n.calculatorAnswerDiagonal}: 14,142,134.21ft',
        '${l10n.calculatorAnswerPerimeter}: 13,333,332yd',
      ],
    );
  });

  testWidgets('the table of sizes writes "Over 19,999,999.99" in the row of a '
      'count over the limit (CA-1571; Section 5.3)', (tester) async {
    // A tablet-wide view: on a phone the two Dimensions tiles overflow with
    // values this long in CoreUI 0.106.0.
    await pumpPage(tester, size: const Size(800, 844));
    final l10n = l10nOf(tester);
    await pressKeys(tester, 'Length 7 0 0 0 0 0 0 ft Width 1 0 0 ft');
    final bloc = blocOf(tester);
    bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
    await settle(tester);
    await tester.tap(
      find.bySemanticsLabel(l10n.calculatorKeypadHandleHideSemantics),
    );
    await settle(tester);

    Finder inPanel(String text) => find.descendant(
      of: find.byKey(const Key('calculator_detail_panel')),
      matching: find.text(text),
    );
    for (final (size, count) in [
      ('48in x 96in', l10n.calculatorValueTooLarge),
      ('48in x 108in', '19,444,444.44'),
      ('48in x 120in', '17,500,000.00'),
    ]) {
      expect(
        tester.getCenter(inPanel(count)).dy,
        tester.getCenter(inPanel(size)).dy,
        reason: size,
      );
    }
  });

  testWidgets('0 − 19999999 × 2 = reads "Below -19,999,999.99", never "Over" '
      '(CA-1571; decision tree row 707)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    await pressKeys(tester, '0 − 1 9 9 9 9 9 9 9 × 2 =');

    expect(find.text(l10n.calculatorErrorTooLarge), findsWidgets);
    expect(
      bigValueOf(l10n.calculatorValueBelowTheLimit, CoreTheme.light()),
      findsOneWidget,
    );
    expect(find.text(l10n.calculatorValueTooLarge), findsNothing);
  });
}
