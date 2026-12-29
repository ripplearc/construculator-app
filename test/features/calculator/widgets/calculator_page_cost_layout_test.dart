import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

/// The room the page makes for a cost and its two pills on a small phone
/// (CA-1633; decision tree rows 840 and 842), in the real font, whose widths
/// decide what fits.
void main() {
  setUpAll(loadAppFontsAll);

  final price = find.byKey(CoreDisplayArea.dependentKeyTestKey(0));
  final waste = find.byKey(CoreDisplayArea.dependentKeyTestKey(1));

  void resize(WidgetTester tester, Size size, {double statusBar = 0}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: statusBar);
    tester.view.viewPadding = FakeViewPadding(top: statusBar);
  }

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Opens the page on a large phone and accepts the cost of 200 Feet × 80
  /// Feet, \$196,800.00, so that only the display is under test when the
  /// screen is then made [size].
  Future<void> showCostAt(
    WidgetTester tester,
    Size size, {
    double statusBar = 0,
    double textScale = 1,
  }) async {
    final rates = FakeCalculatorRatesRepository.withEveryPriceSaved();
    addTearDown(rates.dispose);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    resize(tester, const Size(412, 915));
    await tester.pumpWidget(
      MaterialApp(
        theme: createTestTheme(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: () => calculatorBlocForTests(rates: rates),
        ),
      ),
    );
    await settle(tester);
    final bloc = blocOf(tester);
    for (final event in const <CalculatorEvent>[
      CalculatorDigitPressed('2'),
      CalculatorDigitPressed('0'),
      CalculatorDigitPressed('0'),
      CalculatorUnitSelected(Unit.foot),
      CalculatorOperatorPressed(Operator.multiply),
      CalculatorDigitPressed('8'),
      CalculatorDigitPressed('0'),
      CalculatorUnitSelected(Unit.foot),
      CalculatorEqualsPressed(),
    ]) {
      bloc.add(event);
    }
    await settle(tester);
    bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
    await settle(tester);
    resize(tester, size, statusBar: statusBar);
    await settle(tester);
  }

  final typography = createTestTheme().extension<AppTypographyExtension>();

  Finder textIn(String text, TextStyle? style) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.data == text &&
        widget.style?.fontSize == style?.fontSize,
  );

  Finder title(WidgetTester tester) =>
      textIn(l10nOf(tester).calculatorKeyCost, typography?.titleMediumSemiBold);

  Finder answer() => textIn('\$196,800.00', typography?.headlineLargeSemiBold);

  Finder costOnTheTape() =>
      textIn('\$196,800.00', typography?.bodyMediumSemiBold);

  /// The part of the screen the display shows in: from under the status bar
  /// to the top of the strip.
  Rect displayOf(WidgetTester tester, {double statusBar = 0}) {
    final strip = tester.getRect(find.byType(CoreSuggestionArea));
    return Rect.fromLTRB(strip.left, statusBar, strip.right, strip.top);
  }

  void expectInView(WidgetTester tester, Finder finder, Rect display) {
    final rect = tester.getRect(finder);
    expect(rect.top, greaterThanOrEqualTo(display.top));
    expect(rect.bottom, lessThanOrEqualTo(display.bottom));
    expect(rect.left, greaterThanOrEqualTo(display.left));
    expect(rect.right, lessThanOrEqualTo(display.right));
  }

  Future<void> foldKeypad(WidgetTester tester) async {
    await tester.tap(
      find.bySemanticsLabel(l10nOf(tester).calculatorKeypadHandleHideSemantics),
    );
    await settle(tester);
  }

  for (final textScale in const [1.0, 1.3]) {
    testWidgets('at 370 × 800 with a 40 px status bar and text size '
        '$textScale the answer and both pills are in full view and take a '
        'tap: the tape shows its newest line alone and the title stays', (
      tester,
    ) async {
      await showCostAt(
        tester,
        const Size(370, 800),
        statusBar: 40,
        textScale: textScale,
      );
      final display = displayOf(tester, statusBar: 40);

      for (final finder in [title(tester), answer(), price, waste]) {
        expectInView(tester, finder, display);
      }
      expect(price.hitTestable(), findsOneWidget);
      expect(waste.hitTestable(), findsOneWidget);
      expect(find.text('16,000ft²').hitTestable(), findsNothing);
      expectInView(tester, costOnTheTape(), display);
      expect(tester.takeException(), isNull);
      final l10n = l10nOf(tester);

      await tester.tap(waste);
      await tester.pumpAndSettle();
      expect(find.text(l10n.calculatorWasteEditorTitle), findsOneWidget);
    });
  }

  testWidgets('at 390 × 844 nothing gives way: the whole tape and the title '
      'show over the answer and its pills', (tester) async {
    await showCostAt(tester, const Size(390, 844), statusBar: 47);
    final display = displayOf(tester, statusBar: 47);

    for (final finder in [
      find.text('16,000ft²'),
      title(tester),
      answer(),
      price,
      waste,
    ]) {
      expectInView(tester, finder, display);
    }
  });

  testWidgets('at 370 × 800 a swipe down opens the whole tape that the one '
      'line leaves out', (tester) async {
    await showCostAt(tester, const Size(370, 800), statusBar: 40);
    expect(find.text('16,000ft²').hitTestable(), findsNothing);

    await tester.fling(answer(), const Offset(0, 100), 1000);
    await settle(tester);

    expect(blocOf(tester).state.historyStage, DisplayAreaStage.expandedCurrent);
    expect(find.text('16,000ft²').hitTestable(), findsOneWidget);
  });

  testWidgets('at 360 × 640 the tape is one line, the title hides and the '
      'whole answer shows over the top of the pills; a drag brings both '
      'pills into full view, another the tape', (tester) async {
    await showCostAt(tester, const Size(360, 640), statusBar: 24);
    final display = displayOf(tester, statusBar: 24);

    expect(title(tester), findsNothing);
    expectInView(tester, answer(), display);
    for (final pill in [price, waste]) {
      expect(tester.getTopLeft(pill).dy, lessThan(display.bottom));
    }
    expect(tester.takeException(), isNull);

    await tester.drag(answer(), const Offset(0, -60));
    await settle(tester);
    for (final pill in [price, waste]) {
      expectInView(tester, pill, display);
      expect(pill.hitTestable(), findsOneWidget);
    }

    await tester.dragFrom(display.center, const Offset(0, 200));
    await settle(tester);
    expect(
      blocOf(tester).state.historyStage,
      DisplayAreaStage.collapsed,
      reason: 'the drag scrolls the display; it does not open the history',
    );
    expect(
      find.bySemanticsLabel(l10nOf(tester).closeButton).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('at 360 × 720 the title hides, the answer and both pills are in '
      'full view with no scroll, and a swipe down still opens the whole tape '
      'with the title', (tester) async {
    await showCostAt(tester, const Size(360, 720));
    final display = displayOf(tester);

    expect(title(tester), findsNothing);
    for (final finder in [costOnTheTape(), answer(), price, waste]) {
      expectInView(tester, finder, display);
    }

    await tester.fling(answer(), const Offset(0, 100), 1000);
    await settle(tester);

    expect(blocOf(tester).state.historyStage, DisplayAreaStage.expandedCurrent);
    expect(find.text('16,000ft²').hitTestable(), findsOneWidget);
    expect(title(tester).hitTestable(), findsOneWidget);
  });

  for (final size in const [Size(360, 640), Size(320, 568)]) {
    testWidgets('at ${size.width.toInt()} × ${size.height.toInt()} folding '
        'the keypad gives the display its room back: the title, the answer '
        'and both pills are in full view', (tester) async {
      await showCostAt(tester, size);
      await foldKeypad(tester);
      final display = displayOf(tester);

      for (final finder in [title(tester), answer(), price, waste]) {
        expectInView(tester, finder, display);
      }
      expect(price.hitTestable(), findsOneWidget);
      expect(waste.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('at 360 × 640 the pills the user scrolled to stay in view when '
      'the keypad shows another group of keys', (tester) async {
    await showCostAt(tester, const Size(360, 640), statusBar: 24);
    final display = displayOf(tester, statusBar: 24);
    await tester.drag(answer(), const Offset(0, -60));
    await settle(tester);
    expectInView(tester, price, display);
    final bloc = blocOf(tester);
    final group = bloc.state.currentGroupIndex;

    bloc.add(CalculatorGroupSelected(group + 1));
    await settle(tester);

    expect(bloc.state.currentGroupIndex, group + 1);
    for (final pill in [price, waste]) {
      expectInView(tester, pill, display);
    }
  });

  testWidgets('at 360 × 640 the next key takes the display back to its top, '
      'where the tape is', (tester) async {
    await showCostAt(tester, const Size(360, 640));
    final close = find.bySemanticsLabel(l10nOf(tester).closeButton);
    expect(close.hitTestable(), findsNothing);

    blocOf(tester).add(const CalculatorDigitPressed('7'));
    await settle(tester);

    expect(close.hitTestable(), findsOneWidget);
  });
}
