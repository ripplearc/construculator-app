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

  testWidgets('10 Feet × 12 Feet = then Feet draws "Already in square feet" '
      'and keeps 120ft², never 120ft³ (CA-1624; decision tree row 653)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    final before = bloc.state.tape;

    await press(tester, 'calc_key_feet');
    await settle(tester);

    final l10n = AppLocalizationsEn();
    expect(
      find.text(l10n.calculatorToastAlreadyInUnitTitle('square feet')),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastAreaKeepsItsUnitBody('Feet', '120ft²', 'ft'),
      ),
      findsOneWidget,
    );
    expect(bloc.state.valueText, '120ft²');
    expect(bloc.state.tape, before);
  });

  testWidgets('2 m × 3 m = then m draws "Already in square meters" and keeps '
      '6m² (CA-1624; decision tree row 653)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    await press(tester, 'calc_key_two');
    bloc.add(const CalculatorUnitSelected(Unit.metre));
    await settle(tester);
    await press(tester, 'calc_key_multiply');
    await press(tester, 'calc_key_three');
    bloc.add(const CalculatorUnitSelected(Unit.metre));
    await settle(tester);
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);

    bloc.add(const CalculatorUnitSelected(Unit.metre));
    await settle(tester);

    final l10n = AppLocalizationsEn();
    expect(
      find.text(l10n.calculatorToastAlreadyInUnitTitle('square meters')),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastAreaKeepsItsUnitBody('m', '6m²', 'm')),
      findsOneWidget,
    );
    expect(bloc.state.valueText, '6m²');
  });

  testWidgets('( 450 Feet Feet Feet ) = then Feet draws "Already in cubic '
      'feet" and points at Yards (CA-1624; decision tree row 653)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_paren',
      'calc_key_four',
      'calc_key_five',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_feet',
      'calc_key_feet',
      'calc_key_paren',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    final before = bloc.state.tape;
    expect(bloc.state.valueText, '450ft³');

    await press(tester, 'calc_key_feet');
    await settle(tester);

    final l10n = AppLocalizationsEn();
    expect(
      find.text(l10n.calculatorToastAlreadyInUnitTitle('cubic feet')),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastAlreadyInUnitOtherKeyBody(
          '450ft³',
          'cubic feet',
          'Yards',
          'cubic yards',
        ),
      ),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);
  });

  for (final (size, textScale) in const [
    (Size(390, 844), 1.0),
    (Size(320, 844), 1.0),
    (Size(390, 844), 2.0),
  ]) {
    testWidgets('12 Feet + 6 Inch = then Feet draws "Already in feet", keeps '
        '12ft 6in and overflows nothing at ${size.width.toInt()} px, text '
        'scale $textScale (CA-1624; decision tree row 48)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPage(tester, size: size);
      final bloc = blocOf(tester);
      for (final key in const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
        'calc_key_add',
        'calc_key_six',
        'calc_key_inch',
      ]) {
        await press(tester, key);
      }
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await settle(tester);
      final before = bloc.state.tape;

      await press(tester, 'calc_key_feet');
      await settle(tester);

      final l10n = AppLocalizationsEn();
      expect(
        find.text(l10n.calculatorToastAlreadyInUnitTitle('feet')),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.calculatorToastAlreadyInUnitOtherKeyBody(
            '12ft 6in',
            'feet and inches',
            'Inch',
            'inches',
          ),
        ),
        findsOneWidget,
      );
      expect(bloc.state.valueText, '12ft 6in');
      expect(bloc.state.tape, before);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('50 Feet Feet × 9 Feet = then Yards draws "Already in cubic '
      'yards" and points at Feet, never that the ladder stops at cubic '
      '(CA-1625; decision tree row 640)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_five',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_nine',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    final before = bloc.state.tape;
    expect(bloc.state.valueText, '16.67yd³');

    bloc.add(const CalculatorUnitSelected(Unit.yard));
    await settle(tester);

    final l10n = AppLocalizationsEn();
    expect(
      find.text(l10n.calculatorToastAlreadyInUnitTitle('cubic yards')),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastAlreadyInUnitOtherKeyBody(
          '16.67yd³',
          'cubic yards',
          'Feet',
          'cubic feet',
        ),
      ),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);
  });
}
