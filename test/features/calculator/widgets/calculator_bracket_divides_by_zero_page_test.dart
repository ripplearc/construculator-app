import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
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

  testWidgets('( 1 ÷ 0 then = draws the red Alert "Division by zero" over '
      '"Press ⌫ until the 0 is gone. Type another number, then press ( )." '
      'and keeps the tape; ⌫ closes it and takes the 0, and 4 = lands 0.25 '
      '(CA-1600; Section 5, "An error inside a bracket"; decision tree row '
      '303)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    final title = find.descendant(
      of: find.byKey(const ValueKey('calculator_alert')),
      matching: find.text(l10n.calculatorErrorDivisionByZero),
    );
    final body = find.text(l10n.calculatorToastBracketDividesByZeroBody);

    for (final key in const [
      'calc_key_paren',
      'calc_key_one',
      'calc_key_divide',
      'calc_key_zero',
    ]) {
      await press(tester, key);
    }
    final typed = bloc.state.tape;
    expect(title, findsNothing);

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(title, findsOneWidget);
    expect(body, findsOneWidget);
    expect(bloc.state.tape, typed);

    await press(tester, 'calc_key_delete');
    await settle(tester);
    expect(title, findsNothing);
    expect(body, findsNothing);
    expect(bloc.state.tape.openBracket, isNotNull);

    await press(tester, 'calc_key_four');
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(title, findsNothing);
    expect(bloc.state.valueText, '0.25');
  });
}
