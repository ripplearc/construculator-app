import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../utils/calculator_test_harness.dart';

void main() {
  testWidgets('the Cost and the Weight chip of 2yd³ wear the look of an offer '
      'made with a stored fact, not the look of an answer', (tester) async {
    tester.view.physicalSize = const Size(800, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final bloc = calculatorBlocForTests();
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: () => bloc,
        ),
      ),
    );
    for (final key in const ['two', 'yards', 'yards', 'yards']) {
      await tester.tap(find.byKey(ValueKey('calc_key_$key')));
      await tester.pump();
    }
    await tester.pump(CoreSuggestionArea.animationDuration);
    // No store gives a rate before CA-1633, so the test adds one.
    bloc.emit(
      bloc.state.copyWith(
        stores: TradeStores(
          densities: bloc.state.stores.densities,
          rates: const [CostRate(unit: RateUnit.cubicYard, dollars: 150)],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(CoreSuggestionArea.animationDuration);
    await tester.pump();

    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    final kindByText = {
      for (final chip in [...?strip.aiSuggestions]) chip.value: chip.kind,
    };

    expect(kindByText, {
      r'$300.00 ($150.00/yd³)': SuggestionKind.predictive,
      '4.05 ton (concrete)': SuggestionKind.predictive,
    });
  });
}
