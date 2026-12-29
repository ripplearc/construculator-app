import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../utils/calculator_test_harness.dart';

/// The display of a cost on a small phone, where the tape is one line
/// (CA-1633; decision tree row 840), for a screen reader and a finger.
void main() {
  setUpAll(loadAppFontsAll);

  testWidgets('at 370 × 740 both pills keep their labels and a 48 dp tap '
      'area in both themes, and the newest line is read by its chip alone', (
    tester,
  ) async {
    await setupA11yTest(tester, screenSize: const Size(370, 740));
    final rates = FakeCalculatorRatesRepository.withEveryPriceSaved();
    addTearDown(rates.dispose);
    for (final theme in [createTestTheme(), createTestThemeDark()]) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(theme.brightness),
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: () => calculatorBlocForTests(rates: rates),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bloc = BlocProvider.of<CalculatorBloc>(
        tester.element(find.byType(CoreKeyboard)),
      );
      for (final event in const <CalculatorEvent>[
        CalculatorDigitPressed('2'),
        CalculatorUnitSelected(Unit.foot),
        CalculatorOperatorPressed(Operator.multiply),
        CalculatorDigitPressed('5'),
        CalculatorUnitSelected(Unit.foot),
        CalculatorEqualsPressed(),
      ]) {
        bloc.add(event);
      }
      await tester.pumpAndSettle();
      bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
      await tester.pumpAndSettle();

      for (final (index, label) in [
        (0, '\$12.30/ft²'),
        (1, AppLocalizationsEn().calculatorPillAddWaste),
      ]) {
        final pill = find.byKey(CoreDisplayArea.dependentKeyTestKey(index));
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          pill,
          checkTapTargetSize: false,
          checkTextContrast: false,
        );
        expect(tester.getSemantics(pill).label, contains(label));
        expect(
          tester.getSize(pill).height,
          greaterThanOrEqualTo(kMinInteractiveDimension),
        );
      }
      expect(
        find.bySemanticsLabel(
          '${AppLocalizationsEn().calculatorKeyCost}, \$123.00',
        ),
        findsOneWidget,
      );
    }
  });
}
