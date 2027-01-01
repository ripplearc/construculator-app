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

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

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

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  testWidgets('row 642: a digit on a reopened 3/4in shows the Alert that '
      'names it and leaves the edit open (rule 4.8; CA-1623)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_three',
      'calc_key_divideSymbol',
      'calc_key_four',
      'calc_key_inch',
      'calc_key_add',
      'calc_key_one',
      'calc_key_inch',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(const ValueKey('calc_chip_0')));
    await tester.pump();

    await press(tester, 'calc_key_five');
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastDigitNotAddedTitle('5', '3/4in')),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastDigitNotAddedBody('3/4in')),
      findsOneWidget,
    );
    expect(bloc.state.tape.editing!.index, 0);
    expect(
      [for (final chip in bloc.state.chipsList) chip.value],
      ['3/4in', '+1in'],
    );
  });

  testWidgets('row 644: = that closes an edit of 12ft shows "Nothing to '
      'compute yet" (rule 4.8; CA-1623)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const ['calc_key_one', 'calc_key_two', 'calc_key_feet']) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(const ValueKey('calc_chip_0')));
    await tester.pump();
    expect(bloc.state.tape.editing!.index, 0);

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastNothingToComputeTitle),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastNothingToComputeBody('12ft')),
      findsOneWidget,
    );
    expect(bloc.state.tape.editing, isNull);
  });

  testWidgets('row 611: a tap on 12ft while the + waits opens the chip with '
      'no Alert, and = then shows "Nothing to compute yet" and keeps the + '
      '(row 644)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_add',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(const ValueKey('calc_chip_0')));
    await settle(tester);

    expect(find.byKey(const ValueKey('calculator_alert')), findsNothing);
    expect(bloc.state.tape.editing!.index, 0);

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastNothingToComputeBody('12ft')),
      findsOneWidget,
    );
    expect(
      [for (final chip in bloc.state.chipsList) chip.value],
      ['12ft', '+'],
    );
    expect(bloc.state.tape.editing, isNull);
  });

  for (final (description, keys, chips) in const [
    (
      '10ft ÷',
      ['calc_key_one', 'calc_key_zero', 'calc_key_feet', 'calc_key_divide'],
      ['10ft', '÷'],
    ),
    (
      '5 ÷ 0 =',
      ['calc_key_five', 'calc_key_divide', 'calc_key_zero', 'equals'],
      ['5', null, '÷'],
    ),
  ]) {
    testWidgets('row 554: a tap on the first chip of $description shows "Type '
        'a divisor first" and opens no edit', (tester) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      for (final key in keys) {
        if (key == 'equals') {
          await tester.tap(find.byKey(CoreResultButton.testKey));
          await settle(tester);
        } else {
          await press(tester, key);
        }
      }
      await tester.ensureVisible(find.byKey(const ValueKey('calc_chip_0')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('calc_chip_0')));
      await settle(tester);

      expect(
        find.text(l10n.calculatorToastTypeADivisorFirstTitle),
        findsOneWidget,
      );
      expect(
        find.text(l10n.calculatorToastTypeADivisorFirstBody),
        findsOneWidget,
      );
      expect(bloc.state.tape.editing, isNull);
      expect([for (final chip in bloc.state.chipsList) chip.value], chips);
    });
  }

  for (final (size, valueStaysInSight) in const [
    (Size(390, 844), true),
    (Size(375, 667), true),
    (Size(360, 640), false),
  ]) {
    final outcome = valueStaysInSight
        ? 'leaves the value it names in sight'
        : 'does not cover the value it names';
    testWidgets(
      'on a ${size.width.toInt()} × ${size.height.toInt()} phone "Nothing to '
      'compute yet" does not overflow and $outcome '
      '(decision tree rows 304 and 644; CA-1623)',
      (tester) async {
        final theme = createTestTheme();
        await pumpPage(tester, size: size, theme: theme);
        for (final key in const [
          'calc_key_one',
          'calc_key_eight',
          'calc_key_feet',
        ]) {
          await press(tester, key);
        }
        await tester.tap(find.byKey(CoreResultButton.testKey));
        await settle(tester);

        expect(tester.takeException(), isNull, reason: 'no overflow');
        final box = tester.getRect(
          find.byKey(const ValueKey('calculator_alert')),
        );
        final value = tester.getRect(bigValueOf('18ft', theme));
        expect(value.bottom, lessThanOrEqualTo(box.top));
        if (valueStaysInSight) expect(value.center.dy, greaterThan(0));
      },
    );
  }
}
