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

  testWidgets('a digit past the limit shows the red Alert "Too large" with '
      'its body, and the next key closes it (CA-1236; decision tree row '
      '149)', (tester) async {
    await pumpPage(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    await press(tester, 'calc_key_one');
    for (var typed = 0; typed < 7; typed++) {
      await press(tester, 'calc_key_nine');
    }
    expect(find.text(l10n.calculatorToastTooLargeBody), findsNothing);

    await press(tester, 'calc_key_nine');
    await settle(tester);
    expect(find.text(l10n.calculatorErrorTooLarge), findsOneWidget);
    expect(find.text(l10n.calculatorToastTooLargeBody), findsOneWidget);
    expect(blocOf(tester).state.valueText, '19999999');

    await press(tester, 'calc_key_multiply');
    await settle(tester);
    expect(find.text(l10n.calculatorToastTooLargeBody), findsNothing);
  });
}
