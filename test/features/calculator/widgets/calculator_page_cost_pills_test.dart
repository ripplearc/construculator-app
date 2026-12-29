import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

/// The price and the waste pill under a cost on the page (CA-1633), for a
/// user who saved a price for every unit.
void main() {
  // With the test font's wider glyphs a cost chip and its price do not fit
  // the collapsed row at phone width, and the strip hides them.
  const wideEnoughForACostChip = Size(800, 844);

  setUpAll(loadAppFontsAll);

  Future<void> pumpPage(
    WidgetTester tester, {
    required Size size,
    FakeTradeStoresRepository? stores,
  }) async {
    final rates = FakeCalculatorRatesRepository.withEveryPriceSaved();
    addTearDown(rates.dispose);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: () =>
              calculatorBlocForTests(stores: stores, rates: rates),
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

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(CoreValueEditorSheet), matching: finder);

  Future<void> typeInEditor(WidgetTester tester, List<String> keys) async {
    for (final key in keys) {
      await tester.tap(inEditor(find.byKey(ValueKey(key))));
      await tester.pump();
    }
  }

  group('CalculatorPage, the pills under a cost', () {
    /// Types 2yd³, whose first chip is its cost at \$150.00/yd³, and
    /// accepts it, so the display reads \$300.00 with its two pills.
    Future<void> acceptCostOfAVolume(WidgetTester tester) async {
      for (final key in const [
        'calc_key_two',
        'calc_key_yards',
        'calc_key_yards',
        'calc_key_yards',
      ]) {
        await press(tester, key);
      }
      await settle(tester);
      final strip = tester.widget<CoreSuggestionArea>(
        find.byType(CoreSuggestionArea),
      );
      expect(
        strip.aiSuggestions!.first.label,
        l10nOf(tester).calculatorKeyCost,
      );
      await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
      await tester.pump();
      await tester.pump();
    }

    Future<void> openPill(WidgetTester tester, int index) async {
      await tester.tap(find.byKey(CoreDisplayArea.dependentKeyTestKey(index)));
      await tester.pumpAndSettle();
    }

    testWidgets('the Rate pill under a cost opens the editor titled Edit rate '
        'on the stored rate, labelled by the unit, with an Update key '
        '(CA-1633; term 2.18; walkthrough 20.1 step 8)', (tester) async {
      await pumpPage(tester, size: wideEnoughForACostChip);
      final l10n = l10nOf(tester);
      await acceptCostOfAVolume(tester);
      final display = tester.widget<CoreDisplayArea>(
        find.byType(CoreDisplayArea),
      );
      expect(display.value, '\$300.00');
      expect(
        [
          for (final pill in display.dependentKeys)
            '${pill.label}: ${pill.value}',
        ],
        [': \$150.00/yd³', ': ${l10n.calculatorPillAddWaste}'],
      );

      await openPill(tester, 0);

      expect(
        inEditor(find.text(l10n.calculatorRateEditorTitle)),
        findsOneWidget,
      );
      expect(
        inEditor(find.textContaining(l10n.calculatorRateEditorField('yd³'))),
        findsOneWidget,
      );
      expect(inEditor(find.text('150')), findsOneWidget);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorUpdateButton)),
        findsOneWidget,
      );
      // A tapped chip keeps its highlight for a second.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('15 and Update in the Rate editor price the cost again in '
        'place, \$30.00 with the pill \$15.00/yd³; the Add waste pill opens '
        'the editor titled Edit waste and 10 makes it \$33.00 with the pill '
        'Waste: 10% (walkthroughs 20.1 steps 9 to 12 and 20.2; rows 234, 235 '
        'and 628)', (tester) async {
      await pumpPage(tester, size: wideEnoughForACostChip);
      final l10n = l10nOf(tester);
      await acceptCostOfAVolume(tester);

      await openPill(tester, 0);
      await typeInEditor(tester, const [
        'calc_key_clearAll',
        'calc_key_one',
        'calc_key_five',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      CoreDisplayArea display() =>
          tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(display().value, '\$30.00');
      expect(display().dependentKeys.first.value, '\$15.00/yd³');

      await openPill(tester, 1);
      expect(
        inEditor(find.text(l10n.calculatorWasteEditorTitle)),
        findsOneWidget,
      );
      expect(
        inEditor(find.textContaining(l10n.calculatorWasteEditorField)),
        findsOneWidget,
      );
      expect(inEditor(find.text('0')), findsWidgets);
      await typeInEditor(tester, const [
        'calc_key_clearAll',
        'calc_key_one',
        'calc_key_zero',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(display().value, '\$33.00');
      expect(
        [
          for (final pill in display().dependentKeys)
            '${pill.label}: ${pill.value}',
        ],
        [': \$15.00/yd³', '${l10n.calculatorPillWaste}: 10%'],
      );
    });

    testWidgets('150 and Update in the Waste editor keep it open with "Type a '
        'smaller number." under the field, ⌫ clears the error and 15 is '
        'stored (row 529; term 2.16)', (tester) async {
      await pumpPage(tester, size: wideEnoughForACostChip);
      final l10n = l10nOf(tester);
      await acceptCostOfAVolume(tester);
      final bloc = blocOf(tester);
      final error = inEditor(find.text(l10n.calculatorCostEditorTooLargeError));

      await openPill(tester, 1);
      await typeInEditor(tester, const [
        'calc_key_clearAll',
        'calc_key_one',
        'calc_key_five',
        'calc_key_zero',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(error, findsOneWidget);
      expect(inEditor(find.text('150')), findsOneWidget);
      expect(bloc.state.valueText, '\$300.00');

      await typeInEditor(tester, const ['calc_key_delete']);
      expect(error, findsNothing);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(bloc.state.valueText, '\$345.00');
    });

    for (final (pill, keys, shown) in const [
      (1, ['calc_key_one', 'calc_key_zero', 'calc_key_percent'], '10%'),
      (1, <String>[], ''),
      (
        0,
        ['calc_key_one', 'calc_key_five', 'calc_key_add', 'calc_key_two'],
        '15+2',
      ),
      (0, <String>[], ''),
    ]) {
      final name = pill == 0 ? 'price' : 'waste';
      testWidgets('"$shown" and Update in the $name editor keep it open with '
          'an example of a $name under the field, and the cost stays', (
        tester,
      ) async {
        await pumpPage(tester, size: wideEnoughForACostChip);
        final l10n = l10nOf(tester);
        await acceptCostOfAVolume(tester);
        final bloc = blocOf(tester);
        final error = inEditor(
          find.text(
            pill == 0
                ? l10n.calculatorRateEditorNotANumberError
                : l10n.calculatorWasteEditorNotANumberError,
          ),
        );

        await openPill(tester, pill);
        await typeInEditor(tester, ['calc_key_clearAll', ...keys]);
        if (shown.isNotEmpty) {
          expect(inEditor(find.text(shown)), findsOneWidget);
        }
        expect(error, findsNothing);
        await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
        await tester.pumpAndSettle();

        expect(find.byType(CoreValueEditorSheet), findsOneWidget);
        expect(error, findsOneWidget);
        expect(bloc.state.valueText, '\$300.00');

        await typeInEditor(tester, const [
          'calc_key_clearAll',
          'calc_key_one',
          'calc_key_five',
        ]);
        expect(error, findsNothing);
        await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
        await tester.pumpAndSettle();

        expect(find.byType(CoreValueEditorSheet), findsNothing);
        expect(bloc.state.valueText, pill == 0 ? '\$30.00' : '\$345.00');
      });
    }

    testWidgets('a waste of 99.999% reads so on its pill and in the editor, '
        'and Update on it untouched closes the editor and keeps it', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await stores.updateWaste(
        const StoredWaste(unit: RateUnit.cubicYard, percent: 99.999),
      );
      await pumpPage(tester, size: wideEnoughForACostChip, stores: stores);
      await acceptCostOfAVolume(tester);
      expect(find.textContaining('99.999%'), findsOneWidget);

      await openPill(tester, 1);
      expect(inEditor(find.text('99.999')), findsOneWidget);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(stores.waste[RateUnit.cubicYard.index].percent, 99.999);
      // A tapped chip keeps its highlight for a second.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the two pills stand in one row under the answer at its right '
        'end, the price first and Add waste 8 px after it, and the keypad '
        'does not move when they show (CA-1633, "Where the pills go")', (
      tester,
    ) async {
      await pumpPage(tester, size: wideEnoughForACostChip);
      final keypadTop = tester.getTopLeft(find.byType(CoreKeyboard)).dy;
      await acceptCostOfAVolume(tester);
      await tester.pump(const Duration(seconds: 1));

      final price = tester.getRect(
        find.byKey(CoreDisplayArea.dependentKeyTestKey(0)),
      );
      final waste = tester.getRect(
        find.byKey(CoreDisplayArea.dependentKeyTestKey(1)),
      );
      final answer = tester.getRect(bigValueOf('\$300.00', CoreTheme.light()));
      expect(waste.left - price.right, CoreSpacing.space2);
      expect(waste.center.dy, price.center.dy);
      expect(price.top, greaterThanOrEqualTo(answer.bottom));
      expect(waste.right, answer.right);
      expect(tester.getTopLeft(find.byType(CoreKeyboard)).dy, keypadTop);
    });

    for (final (size, textScale) in const [
      (Size(320, 844), 1.0),
      (Size(390, 844), 2.0),
    ]) {
      testWidgets('at ${size.width} px and text size $textScale the longest '
          'price, \$19,999,999.99/yd³, scrolls into view before its waste, '
          'and a tap opens its editor', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpPage(tester, size: size);
        final l10n = l10nOf(tester);
        final bloc = blocOf(tester);
        for (final key in const [
          'calc_key_two',
          'calc_key_yards',
          'calc_key_yards',
          'calc_key_yards',
        ]) {
          await press(tester, key);
        }
        await settle(tester);
        bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
        await settle(tester);
        bloc
          ..add(const CalculatorRatePillEdited('19999999.99'))
          ..add(const CalculatorWastePillEdited('99.99'));
        await settle(tester);

        expect(tester.takeException(), isNull);
        final display = tester.widget<CoreDisplayArea>(
          find.byType(CoreDisplayArea),
        );
        expect(
          [for (final pill in display.dependentKeys) pill.value],
          ['\$19,999,999.99/yd³', '99.99%'],
        );
        expect(
          tester
              .getTopRight(find.byKey(CoreDisplayArea.dependentKeyTestKey(1)))
              .dx,
          lessThanOrEqualTo(size.width),
        );

        await tester.ensureVisible(
          find.byKey(CoreDisplayArea.dependentKeyTestKey(0)),
        );
        await tester.pump();
        await openPill(tester, 0);
        expect(
          inEditor(find.text(l10n.calculatorRateEditorTitle)),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the Rate editor swiped down changes nothing: the cost and '
        'its pills stay', (tester) async {
      await pumpPage(tester, size: wideEnoughForACostChip);
      final l10n = l10nOf(tester);
      await acceptCostOfAVolume(tester);
      final tape = blocOf(tester).state.tape;

      await openPill(tester, 0);
      await tester.drag(
        inEditor(find.text(l10n.calculatorRateEditorTitle)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(blocOf(tester).state.tape, tape);
      expect(
        tester
            .widget<CoreDisplayArea>(find.byType(CoreDisplayArea))
            .dependentKeys
            .first
            .value,
        '\$150.00/yd³',
      );
      // A tapped chip keeps its highlight for a second.
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
