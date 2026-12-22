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

  testWidgets('⌫ on an angle that + closed keeps the 0 typed in the seconds: '
      '38 D:M:S 30 . 0 5 + ⌫ reads 38°30\'05" and refuses a third digit '
      '(rule 4.10)', (tester) async {
    await pumpPage(tester, size: const Size(600, 844));
    final bloc = blocOf(tester);
    final groups = tester
        .widget<CoreKeyboard>(find.byType(CoreKeyboard))
        .allGroups;
    for (final key in const ['calc_key_three', 'calc_key_eight']) {
      await press(tester, key);
    }
    bloc.add(
      CalculatorGroupSelected(
        groups.indexWhere((group) => group.keys.any((key) => key.id == 'DMS')),
      ),
    );
    await settle(tester);
    for (final key in const [
      'calc_key_DMS',
      'calc_key_three',
      'calc_key_zero',
      'calc_key_decimal',
      'calc_key_zero',
      'calc_key_five',
      'calc_key_add',
      'calc_key_delete',
    ]) {
      await press(tester, key);
    }

    expect(bloc.state.valueText, '38°30\'05"');
    expect(find.text('38°30\'05"'), findsWidgets);

    await press(tester, 'calc_key_three');

    expect(bloc.state.refusal, isNotNull);
    expect(bloc.state.valueText, '38°30\'05"');
  });
}
