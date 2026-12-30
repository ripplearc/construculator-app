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

  testWidgets('5 Feet 1/2 then + shows the red Alert "1/2 has no unit yet" '
      'and keeps 5ft 1/2; ⌫ closes it (decision tree row 186; CA-1607)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    final title = find.text(l10n.calculatorToastPartHasNoUnitYetTitle('1/2'));
    for (final key in const [
      'calc_key_five',
      'calc_key_feet',
      'calc_key_one',
      'calc_key_divideSymbol',
      'calc_key_two',
      'calc_key_add',
    ]) {
      await press(tester, key);
    }
    await settle(tester);

    expect(title, findsOneWidget);
    expect(
      find.text(
        l10n.calculatorToastFractionHasNoUnitYetBody(
          l10n.calculatorKeyInch,
          '5ft 1/2in',
          '1/2',
        ),
      ),
      findsOneWidget,
    );
    expect(bloc.state.valueText, '5ft 1/2');
    expect(bloc.state.tape.chips, hasLength(1));

    await press(tester, 'calc_key_delete');
    await settle(tester);
    expect(title, findsNothing);
    expect(bloc.state.valueText, '5ft 1/');
  });
}
