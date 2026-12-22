import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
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

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  testWidgets('5 ÷ 0 = then Fence draws "Fence needs a length" / "Press C to '
      'start again. Then type a Length, such as Length 75ft.", and the '
      'reopened divisor stays open and takes a 2 (CA-1625; decision tree row '
      '649)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_five',
      'calc_key_divide',
      'calc_key_zero',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    final before = bloc.state.tape;

    bloc.add(const CalculatorGroupSelected(2));
    await settle(tester);
    await press(tester, 'calc_key_Fence');
    await settle(tester);

    final l10n = AppLocalizationsEn();
    expect(
      find.text(
        l10n.calculatorToastMaterialsNeedsLengthTitle(
          l10n.calculatorMaterialsKeyName('fence'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorNeedsStartAgain(l10n.calculatorNeedsThenLengthFix),
      ),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);

    await press(tester, 'calc_key_two');
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(bloc.state.valueText, '2.5');
  });

  for (final (size, textScale) in const [
    (Size(390, 844), 1.0),
    (Size(320, 844), 1.0),
    (Size(390, 844), 2.0),
  ]) {
    testWidgets('( 5 Feet Yards then 2 draws "Add an operator first", types '
        'nothing and overflows nothing at ${size.width.toInt()} px, text '
        'scale $textScale (CA-1625; decision tree row 574)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPage(tester, size: size);
      final bloc = blocOf(tester);
      for (final key in const [
        'calc_key_paren',
        'calc_key_five',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      bloc.add(const CalculatorUnitSelected(Unit.yard));
      await settle(tester);
      final before = bloc.state.tape;

      await press(tester, 'calc_key_two');
      await settle(tester);

      final l10n = AppLocalizationsEn();
      expect(
        find.text(l10n.calculatorToastAddAnOperatorFirstTitle),
        findsOneWidget,
      );
      expect(
        find.text(l10n.calculatorToastAddAnOperatorFirstBody),
        findsOneWidget,
      );
      expect(bloc.state.tape, before);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Width 18 Feet 8 Inch Yards, then 22 Feet × 1 = reads 22ft, '
      'never 40ft 8in (CA-1625; decision tree row 335)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_Width',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_feet',
      'calc_key_eight',
      'calc_key_inch',
    ]) {
      await press(tester, key);
    }
    bloc.add(const CalculatorUnitSelected(Unit.yard));
    await settle(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_one',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);

    expect(bloc.state.valueText, '22ft 0in');
  });
}
