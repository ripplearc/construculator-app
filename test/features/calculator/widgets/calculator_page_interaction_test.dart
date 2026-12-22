import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  testWidgets('keyboard taps reach the bloc through the page callbacks', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);

    await press(tester, 'calc_key_Length');
    expect(bloc.state.labelKeyId, 'Length');
    expect(bloc.state.tape.beingTyped, isNotNull);

    await press(tester, 'calc_key_two');
    await press(tester, 'calc_key_four');
    expect(bloc.state.valueText, '24');

    await press(tester, 'calc_key_delete');
    expect(bloc.state.valueText, '2');

    await press(tester, 'calc_key_feet');
    expect(bloc.state.valueText, '2ft');

    await press(tester, 'calc_key_multiply');
    expect(bloc.state.tape.chips, hasLength(2));

    await press(tester, 'calc_key_three');
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    expect(bloc.state.tape.chips, hasLength(3));
    expect(bloc.state.valueText, '6ft 0in');
    expect(bloc.state.tape.beingTyped, isNull);

    await press(tester, 'calc_key_divideSymbol');
    expect(bloc.state.refusal, isNotNull);

    await press(tester, 'calc_key_clearAll');
    expect(bloc.state.tape, CalculatorState.initial().tape);
    expect(
      bloc.state.bankedTape,
      isNotNull,
      reason: 'C banked the tape with its result (rule 4.9; U1)',
    );
  });

  testWidgets('the keyboard is read in the app\'s words: the bracket key by '
      'its l10n name and hint (CA-1198)', (tester) async {
    await pumpPage(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;

    final bracket = tester.getSemantics(
      find.byKey(const ValueKey('calc_key_paren')),
    );
    expect(bracket.label, contains(l10n.calculatorBracketKeySemantics));
    expect(bracket.hint, l10n.calculatorBracketKeyHint);
  });

  testWidgets('the keyboard shows the app\'s words, not coreui\'s English: '
      'View all, the sheet title, a group header and the unit switch '
      '(CA-1370)', (tester) async {
    await pumpPage(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));

    expect(keyboard.labels, isNot(same(CoreKeyboardLabels.english)));
    expect(keyboard.semantics, isNot(same(CoreKeyboardSemantics.english)));
    expect(
      (
        keyboard.labels.viewAll,
        keyboard.labels.functionKeys,
        keyboard.labels.groupHeader(l10n.calculatorGroupShapes),
        keyboard.labels.measurementSystem,
        keyboard.labels.imperial,
        keyboard.labels.metric,
      ),
      (
        l10n.calculatorViewAllButton,
        l10n.calculatorFunctionKeysTitle,
        l10n.calculatorGroupHeader(l10n.calculatorGroupShapes),
        l10n.calculatorMeasurementSystem,
        l10n.calculatorUnitSystemImperial,
        l10n.calculatorUnitSystemMetric,
      ),
    );

    await tester.tap(find.text(l10n.calculatorViewAllButton));
    await settle(tester);
    expect(find.text(l10n.calculatorFunctionKeysTitle), findsOneWidget);
    expect(find.text(l10n.calculatorMeasurementSystem), findsOneWidget);
  });

  testWidgets('÷ reaches the tape as a division, and % after a result is '
      'refused with a red Alert (CA-1376; rule 4.12)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;

    await press(tester, 'calc_key_eight');
    await press(tester, 'calc_key_divide');
    expect(bloc.state.tape.chips, hasLength(2));

    await press(tester, 'calc_key_two');
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    expect(bloc.state.valueText, '4');

    final tape = bloc.state.tape;
    await press(tester, 'calc_key_percent');
    await settle(tester);
    expect(bloc.state.tape, tape);
    expect(
      find.text(l10n.calculatorToastPercentNeedsAnOperatorTitle),
      findsOneWidget,
    );
  });

  testWidgets('the % key marks a percent on the tape, "+10%", the strip says '
      'what it adds, and = lands the total (CA-1376; decision tree row '
      '386)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_one',
      'calc_key_zero',
      'calc_key_zero',
      'calc_key_zero',
      'calc_key_add',
      'calc_key_five',
      'calc_key_zero',
      'calc_key_zero',
      'calc_key_add',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_percent',
    ]) {
      await press(tester, key);
    }

    expect(
      [for (final chip in bloc.state.chipsList) chip.value],
      ['1000', '+500', '+10%'],
    );
    expect(
      find.text(
        l10n.calculatorNotePercentAddsOfTheTotal('10%', '1,500', '150'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    expect(bloc.state.valueText, '1,650');
    expect(
      find.text(
        l10n.calculatorNotePercentAddsOfTheTotal('10%', '1,500', '150'),
      ),
      findsNothing,
      reason: 'the tip closes on the next key',
    );
  });

  testWidgets('a swipe on the function-key strip selects the next group', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    expect(bloc.state.currentGroupIndex, 0);

    await tester.drag(
      find.byKey(const ValueKey('calc_key_Length')),
      Offset(-CoreKeyboard.groupSwipeThreshold * 3, 0),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(bloc.state.currentGroupIndex, 1);
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
    expect(keyboard.currentGroup, equals(keyboard.allGroups[1].name));
  });

  testWidgets('the "View all" sheet selects a group by its header', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);

    await tester.tap(find.text(AppLocalizationsEn().calculatorViewAllButton));
    await settle(tester);
    expect(find.byType(CoreFunctionKeyBottomSheet), findsOneWidget);

    final materialsHeader = find.textContaining('Materials group');
    await tester.scrollUntilVisible(
      materialsHeader,
      CoreSpacing.space10,
      scrollable: find
          .descendant(
            of: find.byType(ReorderableListView),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 30,
    );
    await tester.ensureVisible(materialsHeader.last);
    await settle(tester);
    await tester.tap(materialsHeader.last);
    await settle(tester);

    expect(find.byType(CoreFunctionKeyBottomSheet), findsNothing);
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
    expect(
      keyboard.allGroups[bloc.state.currentGroupIndex].name.id,
      'Materials',
    );
  });

  testWidgets('the "View all" sheet flips the unit system', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final systemBefore = bloc.state.currentUnitSystem;

    await tester.tap(find.text(AppLocalizationsEn().calculatorViewAllButton));
    await settle(tester);
    await tester.tap(find.byType(CoreSwitch));
    await settle(tester);

    expect(bloc.state.currentUnitSystem, isNot(equals(systemBefore)));
  });

  testWidgets('expanding the display area folds the keyboard away', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);

    for (var i = 0; i < 6; i++) {
      await press(tester, 'calc_key_Length');
      await press(tester, 'calc_key_one');
      await press(tester, 'calc_key_feet');
    }
    expect(bloc.state.chipsList, hasLength(6));
    Align keyboardAlign() => tester.widget<Align>(
      find
          .ancestor(of: find.byType(CoreKeyboard), matching: find.byType(Align))
          .first,
    );
    ScrollPhysics? displayPhysics() => tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
        .physics;
    expect(keyboardAlign().heightFactor, 1.0);
    expect(displayPhysics(), isA<AlwaysScrollableScrollPhysics>());

    await tester.flingFrom(
      tester.getTopLeft(find.byType(CoreDisplayArea)) +
          const Offset(CoreSpacing.space10, CoreSpacing.space10),
      const Offset(0, CoreSpacing.space10 * 5),
      1000,
    );
    await settle(tester);

    expect(displayPhysics(), isA<NeverScrollableScrollPhysics>());
    expect(keyboardAlign().heightFactor, closeTo(0.95, 0.001));
  });

  testWidgets('the display area close control leaves the calculator for Home '
      'with a value being typed, and the tape stays as it was (Section 1.1)', (
    tester,
  ) async {
    final router = FakeAppRouter();
    await pumpPage(tester, router: router);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;

    await press(tester, 'calc_key_Length');
    await press(tester, 'calc_key_seven');
    expect(bloc.state.valueText, '7');
    expect(router.popCalls, 0);

    await tester.tap(find.bySemanticsLabel(l10n.closeButton));
    await tester.pump();
    expect(bloc.state.labelKeyId, 'Length');
    expect(bloc.state.valueText, '7');
    expect(bloc.state.refusal, isNull);
    expect(bloc.state.closesCalculator, isTrue);
    expect(router.popCalls, 1);
  });

  testWidgets('✕ on the empty tape leaves the calculator at once, and no '
      'toast is asked for', (tester) async {
    final router = FakeAppRouter();
    await pumpPage(tester, router: router);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;

    await tester.tap(find.bySemanticsLabel(l10n.closeButton));
    await tester.pump();

    expect(router.popCalls, 1);
    expect(router.navigationHistory, isEmpty);
    expect(blocOf(tester).state.refusal, isNull);

    blocOf(tester).add(const CalculatorGroupSelected(1));
    await tester.pump();

    expect(blocOf(tester).state.closesCalculator, isTrue);
    expect(router.popCalls, 1);
  });

  testWidgets('a bracket is one chip on the tape, in its open face while the '
      'keypad types inside it and in its closed face once it has its ")", '
      'with the chips before it dimmed only while it is open', (tester) async {
    await pumpPage(tester);

    await press(tester, 'calc_key_two');
    await press(tester, 'calc_key_add');
    await press(tester, 'calc_key_paren');
    await press(tester, 'calc_key_three');

    CoreCalculatorChip chipOf(CoreCalculatorChipType type) => tester.widget(
      find.byWidgetPredicate(
        (widget) => widget is CoreCalculatorChip && widget.type == type,
      ),
    );
    final open = chipOf(CoreCalculatorChipType.bracketOpen);
    expect(open.displayedValue, '(3');
    expect(open.factor, CoreIcons.addOperator);
    expect(chipOf(CoreCalculatorChipType.editable).inert, isTrue);

    await press(tester, 'calc_key_paren');

    final closed = chipOf(CoreCalculatorChipType.bracketClosed);
    expect(closed.displayedValue, '(3)');
    expect(closed.factor, CoreIcons.addOperator);
    expect(chipOf(CoreCalculatorChipType.editable).inert, isFalse);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CoreCalculatorChip &&
            widget.type == CoreCalculatorChipType.bracketOpen,
      ),
      findsNothing,
    );
  });

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  testWidgets('"Calculation can\'t be processed" is drawn with the user\'s '
      'own values: 1 + ( 1 Feet + 2 then ( ) keeps the bracket open and '
      'reads "1ft has a unit and 2 has none. Press ⌫ to change 2.", and 78 + '
      '12 Feet = lands the error chip with "Tap 12ft to change it." '
      '(CA-1551; decision tree row 598; S73)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);

    for (final key in const [
      'calc_key_one',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_one',
      'calc_key_feet',
      'calc_key_add',
      'calc_key_two',
      'calc_key_paren',
    ]) {
      await press(tester, key);
    }
    await settle(tester);
    expect(bloc.state.tape.openBracket, isNotNull);
    expect(
      find.text(l10n.calculatorToastIncompatibleKindsTitle),
      findsOneWidget,
    );
    expect(
      find.text('1ft has a unit and 2 has none. Press ⌫ to change 2.'),
      findsOneWidget,
    );

    await press(tester, 'calc_key_clearAll');
    for (final key in const [
      'calc_key_seven',
      'calc_key_eight',
      'calc_key_add',
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(
      find.text('78 has no unit and 12ft has a unit. Tap 12ft to change it.'),
      findsOneWidget,
    );
  });

  testWidgets('"Calculation can\'t be processed" is drawn in a chip edit: '
      '10 Feet + 2 Feet =, tap 10ft, ⌫ ⌫ ⌫, 5, then Lbs keeps the chip open '
      'and reads "5lbs is a weight and 2ft is a length. Press ⌫ to change '
      '5lbs." (CA-1551; decision tree rows 416 and 598)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);

    for (final key in const [
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_add',
      'calc_key_two',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('calc_chip_0')));
    await settle(tester);
    for (final key in const [
      'calc_key_delete',
      'calc_key_delete',
      'calc_key_delete',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }
    bloc.add(const CalculatorGroupSelected(3));
    await settle(tester);
    await press(tester, 'calc_key_lbs');
    await settle(tester);

    expect(bloc.state.tape.editing!.index, 0);
    expect(
      find.text(l10n.calculatorToastIncompatibleKindsTitle),
      findsOneWidget,
    );
    expect(
      find.text(
        '5lbs is a weight and 2ft is a length. Press ⌫ to change 5lbs.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('5 Feet − 10 Feet = then Fence draws "Length must be more '
      'than zero" with the row 407 body over a tape that does not change '
      '(CA-1582; decision tree rows 407 and 466)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_five',
      'calc_key_feet',
      'calc_key_subtract',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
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

    expect(
      find.text(l10n.calculatorToastLengthMoreThanZeroTitle),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastLengthMoreThanZeroBody),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);
  });

  testWidgets('5 Lbs then Fence draws "Fence needs a length" / "5lbs is a '
      'weight. Type a Length first, such as Length 75ft." over a tape that does '
      'not change, and Fence on an empty screen keeps "Then press Fence." (K13; '
      'decision tree row 623)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    await press(tester, 'calc_key_five');
    bloc.add(const CalculatorGroupSelected(3));
    await settle(tester);
    await press(tester, 'calc_key_lbs');
    await settle(tester);
    final before = bloc.state.tape;

    bloc.add(const CalculatorGroupSelected(2));
    await settle(tester);
    await press(tester, 'calc_key_Fence');
    await settle(tester);

    expect(find.text('Fence needs a length'), findsOneWidget);
    expect(
      find.text('5lbs is a weight. Type a Length first, such as Length 75ft.'),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);

    await press(tester, 'calc_key_clearAll');
    await press(tester, 'calc_key_Fence');
    await settle(tester);
    expect(
      find.text('Type a Length first, such as Length 75ft. Then press Fence.'),
      findsOneWidget,
    );
    expect(bloc.state.tape.chips, isEmpty);
  });

  testWidgets('0 Feet Feet Feet then Weight draws "Volume must be more than '
      'zero" with the row 407 body over a tape that does not change '
      '(CA-1582; decision tree row 407)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_feet',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    final before = bloc.state.tape;

    bloc.add(const CalculatorGroupSelected(2));
    await settle(tester);
    await press(tester, 'calc_key_Weight');
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastVolumeMoreThanZeroTitle),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastVolumeMoreThanZeroBody),
      findsOneWidget,
    );
    expect(bloc.state.tape, before);
  });

  testWidgets('( 0 Feet − 12 Feet ) × 10 Feet = then Msnry draws "Area '
      'must be more than zero" with the row 458 body, and the chip stays '
      'Calc (CA-1582; decision tree row 458)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_paren',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_subtract',
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_paren',
      'calc_key_multiply',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    final before = bloc.state.tape;

    bloc.add(const CalculatorGroupSelected(2));
    await settle(tester);
    await press(tester, 'calc_key_Msnry');
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastAreaMoreThanZeroTitle),
      findsOneWidget,
    );
    expect(find.text(l10n.calculatorToastAreaMoreThanZeroBody), findsOneWidget);
    expect(bloc.state.labelKeyId, Tape.calcKey);
    expect(bloc.state.tape, before);
  });

  String equalsFace(WidgetTester tester) =>
      tester.widget<CoreKeyboard>(find.byType(CoreKeyboard)).result.label;

  Future<void> typeRectangle(WidgetTester tester) async {
    for (final key in const [
      'calc_key_Length',
      'calc_key_two',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_Width',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_feet',
      'calc_key_eight',
      'calc_key_inch',
    ]) {
      await press(tester, key);
    }
  }

  testWidgets('the strip shows its placeholder while nothing applies, and '
      'stays empty while it is silent: an open bracket, and 2 ÷ 0 '
      '(Section 1.2, "after an error the area stays empty on purpose"; '
      'row 410)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);

    for (final key in const ['calc_key_paren', 'calc_key_three']) {
      await press(tester, key);
    }
    expect(find.text(l10n.calculatorStripPlaceholder), findsNothing);

    await press(tester, 'calc_key_clearAll');
    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);
    for (final key in const [
      'calc_key_two',
      'calc_key_divide',
      'calc_key_zero',
    ]) {
      await press(tester, key);
    }
    expect(find.text(l10n.calculatorStripPlaceholder), findsNothing);
  });

  testWidgets('a function key pressed with nothing typed under it keeps the '
      'placeholder, alone and after a named side (rule 4.4, "Otherwise the '
      'placeholder"; the remembered values are G3\'s drawer, CA-1074)', (
    tester,
  ) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);

    await press(tester, 'calc_key_Length');
    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);

    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);
  });

  testWidgets('the strip names the answers from l10n over their values and '
      'the conversions by their values alone', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);

    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);
    expect(equalsFace(tester), CalculatorLabelFormatter.equalsSign);

    await typeRectangle(tester);

    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect(
      [for (final chip in strip.aiSuggestions!) '${chip.label}: ${chip.value}'],
      [
        '${l10n.calculatorAnswerArea}: 410.67ft²',
        '${l10n.calculatorAnswerDiagonal}: 28.85ft',
        '${l10n.calculatorAnswerPerimeter}: 81.33ft',
      ],
    );
    expect([
      for (final chip in strip.aiSuggestions!) chip.kind,
    ], everyElement(SuggestionKind.deterministic));
    expect(
      [for (final chip in strip.conversionSuggestions!) chip.value],
      ['224in', '5.69m'],
    );
    expect([
      for (final chip in strip.conversionSuggestions!) chip.label,
    ], everyElement(isEmpty));
    expect([
      for (final chip in strip.conversionSuggestions!) chip.kind,
    ], everyElement(SuggestionKind.conversion));
    if (strip case CoreSuggestionArea(
      conversionSuggestions: final conversions?,
      aiSuggestions: final answers?,
    )) {
      expect(
        [for (final chip in conversions) chip.semanticsLabel],
        [
          l10n.calculatorConversionSemantics(
            '224in',
            l10n.calculatorUnitName(Unit.inch.name),
          ),
          l10n.calculatorConversionSemantics(
            '5.69m',
            l10n.calculatorUnitName(Unit.metre.name),
          ),
        ],
        reason:
            'a conversion keeps the unit name in words for a screen '
            'reader (CA-1073, 6 December 2026, item 1)',
      );
      expect([
        for (final chip in answers) chip.semanticsLabel,
      ], everyElement(isNull));
    } else {
      fail('the strip has no rows');
    }
    expect(find.text(l10n.calculatorAnswerArea), findsOneWidget);
    expect(find.text(l10n.calculatorStripPlaceholder), findsNothing);
    expect(equalsFace(tester), l10n.calculatorAnswerArea);
  });

  testWidgets('an accepted sheet count reads 12.83 Sheets on the value row '
      'and on its chip, with the pill Sheet size: 48in x 96in under it '
      '(G1, CA-1072; rule 4.7; row 217)', (tester) async {
    await pumpPage(tester, size: const Size(800, 844));
    final l10n = l10nOf(tester);
    await typeRectangle(tester);
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    await tester.pump();
    await tester.pump(CoreSuggestionArea.animationDuration);
    await tester.pump();

    await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
    await tester.pump();
    await tester.pump();

    final display = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(display.value, l10n.calculatorValueSheets('12.83'));
    expect(display.chipsList.last.value, l10n.calculatorValueSheets('12.83'));
    expect(display.dependentKeys.single.label, l10n.calculatorPillSheetSize);
    expect(display.dependentKeys.single.value, '48in x 96in');
    expect(display.dependentKeys.single.kind, CoreDependentKeyKind.editable);
    expect(find.byKey(CoreDisplayArea.dependentKeyTestKey(0)), findsOneWidget);
    // A tapped chip keeps its highlight for a second.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('after Area is accepted the strip leads with the sheet counts '
      'as predictive chips, each with its size from l10n, and tapping one '
      'lands Number of sheets (S2a, CA-1090; rule 4.4 rung 2a; row 218)', (
    tester,
  ) async {
    // A tablet-wide view: with the test font's wider glyphs a sheet-count
    // chip does not fit the collapsed row at phone width and the strip hides
    // it behind "+5"; with the app's fonts it fits, ellipsized, as the
    // detail-panel golden shows.
    await pumpPage(tester, size: const Size(800, 844));
    final l10n = l10nOf(tester);
    await typeRectangle(tester);
    await tester.tap(find.byKey(CoreResultButton.testKey));
    // the store's answer follows the landed Area a frame later, and the
    // chips it brings slide in before they can be tapped
    await tester.pump();
    await tester.pump();
    await tester.pump(CoreSuggestionArea.animationDuration);
    await tester.pump();

    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect(
      [for (final chip in strip.aiSuggestions!) '${chip.label}: ${chip.value}'],
      [
        '${l10n.calculatorOfferDrywall}: '
            '${l10n.calculatorOfferSheetCount('12.83', '48in x 96in')}',
        '${l10n.calculatorOfferDrywall}: '
            '${l10n.calculatorOfferSheetCount('11.41', '48in x 108in')}',
        '${l10n.calculatorOfferDrywall}: '
            '${l10n.calculatorOfferSheetCount('10.27', '48in x 120in')}',
        '${l10n.calculatorAnswerDiagonal}: 28.85ft',
        '${l10n.calculatorAnswerPerimeter}: 81.33ft',
      ],
    );
    expect(
      [for (final chip in strip.aiSuggestions!.take(3)) chip.kind],
      [
        SuggestionKind.predictive,
        SuggestionKind.predictive,
        SuggestionKind.predictive,
      ],
    );
    expect(equalsFace(tester), CalculatorLabelFormatter.equalsSign);

    await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
    await tester.pump();
    await tester.pump();

    final bloc = blocOf(tester);
    expect(bloc.state.refusal, isNull);
    expect(
      [for (final chip in bloc.state.chipsList) '${chip.label}${chip.value}'],
      ['Length22ft', 'Width18ft 8in', 'Area410.67ft²', 'Number of sheets12.83'],
    );
    expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
    expect(bloc.state.valueText, '12.83');
    expect(find.text(l10n.calculatorAnswerNumberOfSheets), findsWidgets);
    final after = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect(
      [for (final chip in after.aiSuggestions!.take(2)) chip.value],
      [
        l10n.calculatorOfferSheetCount('11.41', '48in x 108in'),
        l10n.calculatorOfferSheetCount('10.27', '48in x 120in'),
      ],
    );
    // A tapped chip keeps its highlight for a second.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a volume\'s Weight chip names its material in the chip and '
      'to a screen reader, "Weight: 4.05 ton (concrete)", and a volume too '
      'heavy in every material has no Weight chip (term 2.10; decision tree '
      'rows 231 and 588; Section 5, "Too large")', (tester) async {
    await pumpPage(tester, size: const Size(800, 844));
    final l10n = l10nOf(tester);
    Future<void> typeVolume(List<String> digits) async {
      for (final key in [
        for (final digit in digits) 'calc_key_$digit',
        'calc_key_yards',
        'calc_key_yards',
        'calc_key_yards',
      ]) {
        await press(tester, key);
      }
      await tester.pump();
      await tester.pump(CoreSuggestionArea.animationDuration);
      await tester.pump();
    }

    await typeVolume(const ['two']);

    final weight = l10n.calculatorOfferWeight('4.05 ton', 'concrete');
    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect([for (final chip in strip.aiSuggestions!) chip.value], [weight]);
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(weight))), findsWidgets);

    await press(tester, 'calc_key_clearAll');
    await typeVolume(const [
      'one',
      'nine',
      'nine',
      'nine',
      'nine',
      'nine',
      'nine',
      'nine',
    ]);

    expect(find.textContaining('concrete'), findsNothing);
    expect(find.textContaining('gravel'), findsNothing);
    expect(find.textContaining('sand'), findsNothing);
  });

  testWidgets('tapping a strip chip lands its answer on the tape, and the '
      'equals key reads = while the strip still offers the next answer, '
      'since = after a result lands nothing', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    await typeRectangle(tester);

    await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
    await tester.pump();

    expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
    expect(bloc.state.valueText, '410.67ft²');
    expect(find.text(l10n.calculatorAnswerArea), findsWidgets);
    // the sheet counts lead after an accepted Area (S2a); Diagonal follows
    expect(bloc.state.suggestions.first.key, Trade.drywall.offerKey);
    expect(bloc.state.suggestions[3].key, DeterministicRules.diagonalKey);
    expect(bloc.state.equalsKeyId, isNull);
    expect(equalsFace(tester), CalculatorLabelFormatter.equalsSign);

    await tester.tap(find.byKey(CoreSuggestionArea.conversionChipTestKey(0)));
    await tester.pump();

    expect(bloc.state.valueText, '45.63yd²');
    // A tapped chip keeps its highlight for a second.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a suggestion whose name does not fit keeps the = sign on the '
      'key, and = still lands it', (tester) async {
    // A tablet-wide view: CoreCalculatorChip and the label row do not yet
    // ellipsize a key as long as "Pitch-rise per 12in run" at phone width.
    // TODO: [CA-1405] Run this test at 390 px once CoreUI cuts the label.
    // https://ripplearc.youtrack.cloud/issue/CA-1405
    await pumpPage(tester, size: const Size(800, 844));
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_Rise',
      'calc_key_six',
      'calc_key_feet',
      'calc_key_Run',
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }

    expect(bloc.state.equalsKeyId, DeterministicRules.pitchRiseKey);
    expect(equalsFace(tester), CalculatorLabelFormatter.equalsSign);

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();

    expect(bloc.state.labelKeyId, DeterministicRules.pitchRiseKey);
    expect(bloc.state.valueText, '6in/12in');
  });

  testWidgets('the equals key reads Calc while a chain is pending and Ans '
      'while it continues from a result', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_seven',
      'calc_key_eight',
      'calc_key_multiply',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }
    expect(equalsFace(tester), l10n.calculatorResultCalc);

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    await press(tester, 'calc_key_multiply');
    await press(tester, 'calc_key_two');

    expect(equalsFace(tester), l10n.calculatorEqualsAns);
  });

  testWidgets('the label row names the reading of a bare number, and the '
      'value row writes it after the number: on an Imperial phone Pitch '
      '8.45 is 8.45in/12in (CA-1541)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Pitch',
      'calc_key_eight',
      'calc_key_decimal',
      'calc_key_four',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }

    final display = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(
      display.label,
      '${l10n.calculatorKeyPitch} · ${l10n.calculatorReadingRisePerFoot}',
    );
    expect(display.isTyping, isTrue);
    expect(display.value, '8.45in/12in');
  });

  testWidgets('the label reads Value over a finished bare value, as over '
      'one still typed (term 2.6)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    await press(tester, 'calc_key_one');
    await press(tester, 'calc_key_two');
    var display = tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
    expect(display.label, l10n.calculatorLabelValue);
    expect(display.isTyping, isTrue);

    await press(tester, 'calc_key_feet');

    display = tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
    expect(display.label, l10n.calculatorLabelValue);
    expect(display.isTyping, isFalse);
    expect(display.value, '12ft');
    expect(find.text(l10n.calculatorLabelValue), findsOneWidget);
  });

  testWidgets('the label row names the reading of a bare number and the '
      'Read-as pill offers the other one; a tap re-reads the number and the '
      'conversions row folds while the pill shows', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Pitch',
      'calc_key_eight',
      'calc_key_decimal',
      'calc_key_four',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }

    final display = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(
      display.label,
      '${l10n.calculatorKeyPitch} · ${l10n.calculatorReadingRisePerFoot}',
    );
    expect(display.isTyping, isTrue);
    expect(display.value, '8.45in/12in');
    expect(
      display.dependentKeys.single.label,
      l10n.calculatorPillInputAs('8.45in/12in'),
    );
    expect(display.dependentKeys.single.value, '8.45°');
    expect(display.dependentKeys.single.kind, CoreDependentKeyKind.offer);
    expect(
      display.dependentKeys.single.semanticsHint,
      l10n.calculatorPillReadAsHint,
    );
    expect(
      tester
          .widget<CoreSuggestionArea>(find.byType(CoreSuggestionArea))
          .secondRowHidden,
      isTrue,
    );

    await tester.tap(find.byKey(CoreDisplayArea.dependentKeyTestKey(0)));
    await tester.pump();

    expect(bloc.state.valueText, '8.45°');
    final reRead = tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
    expect(
      reRead.label,
      '${l10n.calculatorKeyPitch} · ${l10n.calculatorReadingDegrees}',
    );
    expect(
      reRead.dependentKeys.single.label,
      l10n.calculatorPillInputAs('8.45°'),
    );
    expect(
      reRead.dependentKeys.single.value,
      '8.45in/12in',
      reason: 'the way back, never D:M:S (decision tree row 260)',
    );

    await tester.tap(find.byKey(CoreDisplayArea.dependentKeyTestKey(0)));
    await tester.pump();

    expect(
      bloc.state.valueText,
      '8.45in/12in',
      reason: 'the pill toggles (S86)',
    );
  });

  testWidgets('= while the pitch note holds the strip shows a red Alert in '
      'the words of the note, and the tape stays (decision tree row 375)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Pitch',
      'calc_key_nine',
      'calc_key_five',
      'calc_key_Run',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    final before = bloc.state.tape;

    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);

    expect(
      find.text(l10n.calculatorToastPitchUnderRightAngleTitle),
      findsOneWidget,
    );
    expect(find.text(l10n.calculatorToastEditThePitchChipBody), findsOneWidget);
    expect(bloc.state.tape, before);
    expect(
      find.text(l10n.calculatorNotePitchUnderRightAngle),
      findsOneWidget,
      reason: 'the note stays while its cause stays',
    );
  });

  testWidgets('a typed area beside one Length shows the red Alert in the '
      'words of row 619, Case 1', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Length',
      'calc_key_three',
      'calc_key_inch',
      'calc_key_two',
      'calc_key_inch',
      'calc_key_inch',
    ]) {
      await press(tester, key);
    }
    await settle(tester);

    expect(
      find.text(
        l10n.calculatorToastLastKeyPressDidNothingTitle(l10n.calculatorKeyInch),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastDoesNotGoWithAnAreaBody(
          l10n.calculatorKeyLength,
          '3in',
          '2',
          'in',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a volume beside Height alone shows the red Alert in the '
      'words of row 619, Case 2', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Height',
      'calc_key_nine',
      'calc_key_inch',
      'calc_key_five',
      'calc_key_zero',
      'calc_key_inch',
      'calc_key_inch',
      'calc_key_inch',
    ]) {
      await press(tester, key);
    }
    await settle(tester);

    expect(
      find.text(
        l10n.calculatorToastLastKeyPressDidNothingTitle(l10n.calculatorKeyInch),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastGoesWithAnAreaNotAVolumeBody(
          l10n.calculatorKeyHeight,
          '9in',
          '50',
          'in',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a chip with no key is named by its operator, and a closed '
      'bracket by its inside over its value', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_three',
      'calc_key_multiply',
      'calc_key_four',
    ]) {
      await press(tester, key);
    }
    var display = tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
    expect(display.label, l10n.calculatorOperatorMultiplication);
    expect(display.value, '4');

    await press(tester, 'calc_key_paren');

    display = tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));
    expect(display.label, '${l10n.calculatorOperatorAddition} · (3×4)');
    expect(display.isTyping, isFalse);
    expect(display.value, '12');
  });

  testWidgets('a strip note stays on the screen while a length is named '
      'after the pitch, because it empties the conversions row too '
      '(Sections 1.8 and 5.4)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Pitch',
      'calc_key_nine',
      'calc_key_five',
      'calc_key_Run',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }

    final strip = tester.widget<CoreSuggestionArea>(
      find.byType(CoreSuggestionArea),
    );
    expect(strip.aiSuggestions, isEmpty);
    expect(strip.conversionSuggestions, isEmpty);
    expect(find.text(l10n.calculatorNotePitchUnderRightAngle), findsOneWidget);
    expect(find.text('120in'), findsNothing);
  });

  testWidgets('a strip note takes the whole strip, in its own slot: no '
      'suggestion chip and no placeholder while it shows, and both return '
      'when it clears (CA-1094, acceptance criterion 3)', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Pitch',
      'calc_key_nine',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }

    expect(find.text(l10n.calculatorNotePitchUnderRightAngle), findsOneWidget);
    expect(find.byKey(CoreSuggestionArea.chipTestKey(0)), findsNothing);
    expect(find.text(l10n.calculatorStripPlaceholder), findsNothing);

    await press(tester, 'calc_key_clearAll');

    expect(find.text(l10n.calculatorNotePitchUnderRightAngle), findsNothing);
    expect(find.text(l10n.calculatorStripPlaceholder), findsOneWidget);

    for (final key in const ['calc_key_Slope', 'calc_key_seven']) {
      await press(tester, key);
    }
    expect(
      find.byKey(CoreSuggestionArea.chipTestKey(0)),
      findsOneWidget,
      reason: 'the suggestions come back once no note holds the strip',
    );
  });

  testWidgets(
    'a swipe on the function-key strip moves to the next group and back, '
    'through the bloc (Section 1.3)',
    (tester) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);

      await tester.drag(
        find.byKey(const ValueKey('calc_key_Width')),
        const Offset(-120, 0),
      );
      await settle(tester);
      expect(bloc.state.currentGroupIndex, 1);
      expect(
        tester.widget<CoreKeyboard>(find.byType(CoreKeyboard)).currentGroup.id,
        CalculatorGroupId.shapes,
      );

      await tester.drag(
        find.byKey(const ValueKey('calc_key_Diameter')),
        const Offset(120, 0),
      );
      await settle(tester);
      expect(bloc.state.currentGroupIndex, 0);
    },
  );

  testWidgets('a new locale hands the keyboard a new list of groups, so the '
      'words follow the language even while the order stands (T1b F1)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Future<void> pumpIn(Locale locale) => tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: locale,
            child: CalculatorPage(
              router: FakeAppRouter(),
              calculatorBlocFactory: calculatorBlocForTests,
            ),
          ),
        ),
      ),
    );
    List<FunctionGroup> groups() =>
        tester.widget<CoreKeyboard>(find.byType(CoreKeyboard)).allGroups;

    await pumpIn(const Locale('en'));
    final before = groups();
    await pumpIn(const Locale('en'));
    expect(
      identical(groups(), before),
      isTrue,
      reason: 'the same locale keeps the list the sheet was handed',
    );
    await pumpIn(const Locale('en', 'US'));
    expect(
      identical(groups(), before),
      isFalse,
      reason: 'a new locale rebuilds the groups, so the list is new',
    );
    expect(
      [for (final group in groups()) group.name.id],
      [for (final group in before) group.name.id],
    );
  });

  testWidgets('every function key of the five groups sends its id to the tape '
      '(Section 3)', (tester) async {
    // Wider than a phone: CoreUI's label row overflows at 390 px under a
    // trig chip's long label (CA-1405), and an overflow fails the test.
    await pumpPage(tester, size: const Size(600, 844));
    final bloc = blocOf(tester);
    final groups = tester
        .widget<CoreKeyboard>(find.byType(CoreKeyboard))
        .allGroups;
    expect(groups, hasLength(5));

    for (final (index, group) in groups.indexed) {
      bloc.add(CalculatorGroupSelected(index));
      await settle(tester);
      for (final key in group.keys) {
        bloc.add(const CalculatorResetRequested());
        await tester.pump();
        await press(tester, 'calc_key_${key.id}');
        final state = bloc.state;
        // A named chip opens (a trig key names it by its function, Sine
        // for SIN), or the tape says why it refused the key: either way the
        // key reached the tape, where a reset had left nothing.
        expect(
          state.labelKeyId != null || state.refusal != null,
          isTrue,
          reason: '${key.id} of ${group.name.id} did not reach the tape',
        );
      }
    }
  });

  group('W1: the settings', () {
    late CalculatorTestHarness harness;

    setUpAll(loadAppFontsAll);

    setUp(() => harness = CalculatorTestHarness());

    tearDown(() => harness.dispose());

    Future<void> pumpSignedIn(
      WidgetTester tester, {
      bool signedIn = true,
      Size size = const Size(390, 844),
      double textScale = 1.0,
    }) async {
      if (signedIn) harness.signIn(harness.userWith({}));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: createTestTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: harness.createBloc,
          ),
        ),
      );
    }

    String pillLabel(WidgetTester tester) => tester
        .widget<CoreButton>(find.byKey(CalculatorPage.unitsPillKey))
        .label!;

    testWidgets('the pill sits in the display area\'s own empty tape row, '
        'not beside the display (CA-1375, acceptance criterion 1)', (
      tester,
    ) async {
      await pumpSignedIn(tester);

      expect(
        find.descendant(
          of: find.byType(CoreDisplayArea),
          matching: find.byKey(CalculatorPage.unitsPillKey),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the System of units pill reads Imperial on the empty tape '
        'row, hides while anything is typed, and one tap switches it with '
        'the choice kept (S121)', (tester) async {
      await pumpSignedIn(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);

      expect(pillLabel(tester), l10n.calculatorUnitsImperial);
      expect(
        tester.getSemantics(find.byKey(CalculatorPage.unitsPillKey)).hint,
        l10n.calculatorUnitsSwitchToMetric,
      );

      await press(tester, 'calc_key_five');
      expect(find.byKey(CalculatorPage.unitsPillKey), findsNothing);

      await press(tester, 'calc_key_clearAll');
      expect(pillLabel(tester), l10n.calculatorUnitsImperial);

      await tester.tap(find.byKey(CalculatorPage.unitsPillKey));
      await tester.pump();
      expect(pillLabel(tester), l10n.calculatorUnitsMetric);
      expect(
        tester.getSemantics(find.byKey(CalculatorPage.unitsPillKey)).hint,
        l10n.calculatorUnitsSwitchToImperial,
      );
      expect(bloc.state.currentUnitSystem, UnitSystem.metric);
      expect(
        tester
            .widget<CoreKeyboard>(find.byType(CoreKeyboard))
            .currentUnitSystem,
        UnitSystem.metric,
      );
      expect(find.text(l10n.calculatorSettingUpdatedMessage), findsNothing);

      await press(tester, 'calc_key_five');
      await press(tester, 'calc_key_clearAll');
      expect(pillLabel(tester), l10n.calculatorUnitsMetric);

      await press(tester, 'calc_key_paren');
      expect(find.byKey(CalculatorPage.unitsPillKey), findsNothing);

      await press(tester, 'calc_key_clearAll');
      await tester.tap(find.byKey(CalculatorPage.unitsPillKey));
      await tester.pump();
      expect(pillLabel(tester), l10n.calculatorUnitsImperial);
      expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
    });

    testWidgets('the placeholder text and the pill share the empty tape row: '
        'on a narrow phone and at a larger text size the text wraps before '
        'the pill and never runs under it', (tester) async {
      for (final (size, textScale) in const [
        (Size(360, 844), 1.0),
        (Size(320, 844), 1.0),
        (Size(390, 844), 1.3),
        (Size(360, 844), 1.5),
        // TODO: [CA-1492] Add 320 x 844 at 2.0 once CoreDisplayArea's empty
        // tape row grows to fit its placeholder there; today the last line is
        // cut by 24 px. https://ripplearc.youtrack.cloud/issue/CA-1492
        (Size(360, 844), 2.0),
      ]) {
        await pumpSignedIn(tester, size: size, textScale: textScale);
        final l10n = l10nOf(tester);

        final text = tester.getRect(
          find.text(l10n.calculatorHistoryPlaceholder),
        );
        final pill = tester.getRect(find.byKey(CalculatorPage.unitsPillKey));
        final panel = tester.getRect(find.byType(CoreDisplayArea));

        expect(
          text.right,
          lessThanOrEqualTo(pill.left),
          reason: '$size at text size $textScale',
        );
        expect(
          text.bottom,
          lessThanOrEqualTo(panel.bottom),
          reason: '$size at text size $textScale',
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a setting sheet opens with the tick on the current choice, '
        'Update writes the setting, re-renders the result and toasts '
        '(walkthrough 22.2)', (tester) async {
      await pumpSignedIn(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      for (final key in const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_inch',
        'calc_key_divide',
        'calc_key_three',
      ]) {
        await press(tester, key);
      }
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      expect(bloc.state.valueText, '0ft 3-5/16in');

      bloc.add(
        const CalculatorSettingSheetOpened(
          CalculatorSetting.fractionResolution,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.text(l10n.calculatorSettingFractionResolution),
        findsOneWidget,
      );
      expect(find.text(l10n.calculatorOptionFraction(16)), findsOneWidget);
      expect(
        tester.getSemantics(
          find.byKey(CalculatorPage.settingOptionKey('sixteenth')),
        ),
        isSemantics(isSelected: true, isButton: true, hasTapAction: true),
      );

      await tester.tap(find.byKey(CalculatorPage.settingOptionKey('half')));
      await tester.pump();
      await tester.tap(find.byKey(CalculatorPage.settingUpdateKey));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(bloc.state.openSettingSheet, isNull);
      expect(bloc.state.valueText, '0ft 3-1/2in');
      expect(
        find.text(l10n.calculatorSettingFractionResolution),
        findsOneWidget,
      );
      expect(find.text(l10n.calculatorSettingUpdatedMessage), findsOneWidget);
      expect(find.byKey(CalculatorPage.settingUpdateKey), findsNothing);
    });

    testWidgets('Update on the choice already in force closes the sheet with '
        'no save and no toast', (tester) async {
      await pumpSignedIn(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);

      bloc.add(
        const CalculatorSettingSheetOpened(
          CalculatorSetting.fractionResolution,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getSemantics(
          find.byKey(CalculatorPage.settingOptionKey('sixteenth')),
        ),
        isSemantics(isSelected: true),
      );

      await tester.tap(find.byKey(CalculatorPage.settingUpdateKey));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(bloc.state.openSettingSheet, isNull);
      expect(find.byKey(CalculatorPage.settingUpdateKey), findsNothing);
      expect(find.text(l10n.calculatorSettingUpdatedMessage), findsNothing);
      expect(harness.authRepository.updateProfileCalls, isEmpty);
    });

    testWidgets('a sheet closed without Update changes nothing', (
      tester,
    ) async {
      await pumpSignedIn(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);

      bloc.add(
        const CalculatorSettingSheetOpened(CalculatorSetting.densityUnit),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text(l10n.calculatorSettingDensityDisplayUnit),
        findsOneWidget,
      );
      expect(
        find.text(l10n.calculatorOptionDensityKilogramsPerCubicMetre),
        findsOneWidget,
      );

      await tester.tap(find.bySemanticsLabel(l10n.calculatorSettingBack));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(bloc.state.openSettingSheet, isNull);
      expect(bloc.state.tape.preferences, CalculatorPreferences.defaults);
      expect(find.text(l10n.calculatorSettingUpdatedMessage), findsNothing);
    });

    testWidgets('a choice that could not be saved stays on screen and says '
        'so', (tester) async {
      await pumpSignedIn(tester, signedIn: false);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);

      bloc.add(
        const CalculatorSettingSheetOpened(CalculatorSetting.tonDefinition),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(CalculatorPage.settingOptionKey('longTon')));
      await tester.pump();
      await tester.tap(find.byKey(CalculatorPage.settingUpdateKey));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(bloc.state.tape.preferences.tonDefinition, TonDefinition.longTon);
      expect(find.text(l10n.calculatorSettingSaveFailed), findsOneWidget);
      expect(find.text(l10n.calculatorSettingUpdatedMessage), findsNothing);
    });

    testWidgets('the tick follows a setting synced from another device while '
        'the sheet is open', (tester) async {
      await pumpSignedIn(tester);
      final bloc = blocOf(tester);

      bloc.add(
        const CalculatorSettingSheetOpened(
          CalculatorSetting.fractionResolution,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getSemantics(
          find.byKey(CalculatorPage.settingOptionKey('sixteenth')),
        ),
        isSemantics(isSelected: true),
      );

      harness.announce(
        harness.userWith({
          'calculator': {'fractional_resolution': 2},
        }),
      );
      await tester.pump();
      await tester.pump();

      expect(
        tester.getSemantics(
          find.byKey(CalculatorPage.settingOptionKey('half')),
        ),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(
          find.byKey(CalculatorPage.settingOptionKey('sixteenth')),
        ),
        isSemantics(isSelected: false),
      );
    });
  });

  testWidgets('a tap on an input chip reopens it, the result after it is '
      'drawn dashed, and a second tap seals it again (rule 4.8)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_Length',
      'calc_key_two',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_Width',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await settle(tester);
    await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
    await settle(tester);
    expect(bloc.state.labelKeyId, 'Area');

    CoreCalculatorChipType faceOf(int index) => tester
        .widget<CoreCalculatorChip>(find.byKey(ValueKey('calc_chip_$index')))
        .type;
    final length = find.byKey(const ValueKey('calc_chip_0'));
    await tester.tap(length);
    await settle(tester);

    expect(bloc.state.tape.editing!.index, 0);
    expect(faceOf(0), CoreCalculatorChipType.active);
    expect(faceOf(2), CoreCalculatorChipType.dashed);
    expect(bloc.state.valueText, '22ft');

    await tester.tap(length);
    await settle(tester);

    expect(bloc.state.tape.editing, isNull);
    expect(faceOf(0), CoreCalculatorChipType.editable);
    expect(faceOf(2), CoreCalculatorChipType.result);
  });

  testWidgets('the bracket key while a chip is being edited shows the '
      '"Finish the edit first" Alert and leaves the edit open; tapping the '
      'chip again closes the edit and the key banks the tape and opens a '
      'bracket on a new one (Section 5.5, "Edit cannot be abandoned"; '
      'CA-1514; row 319, case 2)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_three',
      'calc_key_multiply',
      'calc_key_four',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('calc_chip_1')));
    await tester.pump();
    expect(bloc.state.tape.editing, isNotNull);

    await press(tester, 'calc_key_paren');
    await settle(tester);

    expect(bloc.state.toast, const CalculatorFinishTheEditToast());
    expect(find.text(l10n.calculatorToastFinishTheEditTitle), findsOneWidget);
    expect(find.text(l10n.calculatorToastFinishTheEditBody), findsOneWidget);
    expect(bloc.state.tape.editing, isNotNull);
    expect(bloc.state.tape.openBracket, isNull);
    expect(
      [for (final chip in bloc.state.chipsList) chip.value],
      ['2', '+3', '×4', '20'],
    );

    await tester.tap(find.byKey(const ValueKey('calc_chip_1')));
    await tester.pump();
    await press(tester, 'calc_key_paren');
    await settle(tester);
    expect(bloc.state.tape.editing, isNull);
    expect(bloc.state.tape.openBracket, isNotNull);
    expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
  });

  testWidgets('a strip chip tapped while an operator waits for its number '
      'shows the "Type a number first" Alert, and the chip and the operator '
      'stay (Section 5.1, "Type a number first"; CA-1515)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_Width',
      'calc_key_one',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_multiply',
    ]) {
      await press(tester, key);
    }
    await tester.pump(CoreSuggestionArea.animationDuration);
    expect(bloc.state.suggestions.first.key, DeterministicRules.areaKey);

    await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
    await settle(tester);

    expect(
      bloc.state.toast,
      const CalculatorTypeANumberFirstToast(operator: '×'),
    );
    expect(
      find.text(l10n.calculatorToastTypeANumberFirstTitle),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastTypeANumberOrBackspaceBody('×')),
      findsOneWidget,
    );
    expect(
      [for (final chip in bloc.state.chipsList) chip.value],
      ['12ft', '10ft', '×'],
    );
    expect(bloc.state.suggestions.first.key, DeterministicRules.areaKey);
  });

  testWidgets('a banked tape shows the "Saved to history" card with its '
      'result, Undo and View, with no timer; Undo brings the tape back and '
      'View closes the card (Section 1.7, term 2.19; CA-1091)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_three',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    final finished = bloc.state.tape;

    bloc.add(CalculatorSessionBanked(finished));
    await settle(tester);
    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Calc 5', findRichText: true), findsOneWidget);
    expect(
      find.text(l10n.calculatorUndoButton, findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorViewHistoryButton, findRichText: true),
      findsOneWidget,
    );
    expect(
      tester.widget<Toast>(find.byType(Toast)).duration,
      isNull,
      reason:
          'the card has no timer: it stays until it is answered or the '
          'next key (Section 1.7)',
    );

    await tester.tap(find.text(l10n.calculatorUndoButton, findRichText: true));
    await settle(tester);
    expect(bloc.state.tape, finished);
    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsNothing,
    );

    bloc.add(CalculatorSessionBanked(finished));
    await settle(tester);
    await tester.tap(
      find.text(l10n.calculatorViewHistoryButton, findRichText: true),
    );
    await settle(tester);
    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsNothing,
    );
  });

  testWidgets('after View the keys stay on screen and still type, and a '
      'swipe on the display leaves them there: the keypad and the display '
      'are on the same stage (Section 1.7, rule 4.13; CA-1091)', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_three',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    final finished = bloc.state.tape;
    bloc.add(CalculatorSessionBanked(finished));
    await settle(tester);

    await tester.tap(
      find.text(l10n.calculatorViewHistoryButton, findRichText: true),
    );
    await settle(tester);

    const nine = ValueKey('calc_key_nine');
    expect(find.byKey(nine).hitTestable(), findsOneWidget);
    expect(bloc.state.historyStage, DisplayAreaStage.collapsed);

    await tester.flingFrom(
      tester.getTopLeft(find.byType(CoreDisplayArea)) +
          const Offset(CoreSpacing.space10, CoreSpacing.space10),
      const Offset(0, -CoreSpacing.space10 * 5),
      1000,
    );
    await settle(tester);
    expect(find.byKey(nine).hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(nine));
    await tester.pump();
    expect(bloc.state.valueText, '9');
    expect(
      bloc.state.tape.chips,
      hasLength(1),
      reason: 'a digit after the answer starts a clean tape (U1, CA-1097)',
    );
  });

  testWidgets('typing 9 after 12ft × 5ft = starts a new tape and shows '
      '"Saved to history" with Calc 60ft², Undo and View; Undo brings Calc '
      '60ft² back, drops the 9 and takes the session out of history '
      '(walkthrough 13.2; S62; decision tree row 317; U1, CA-1097)', (
    tester,
  ) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    await pumpPage(tester, history: history);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_five',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    final finished = bloc.state.tape;
    expect(bloc.state.valueText, '60ft²');

    await press(tester, 'calc_key_nine');
    await settle(tester);

    expect(bloc.state.tape.chips, hasLength(1));
    expect(bloc.state.valueText, '9');
    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Calc 60ft²', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorViewHistoryButton, findRichText: true),
      findsOneWidget,
    );
    expect(history.sessions.single.resultText, '60ft²');

    await tester.tap(find.text(l10n.calculatorUndoButton, findRichText: true));
    await settle(tester);

    expect(bloc.state.tape, finished);
    expect(bloc.state.valueText, '60ft²');
    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsNothing,
    );
    expect(history.sessions, isEmpty);
  });

  testWidgets('an operator after a result carries it forward: the card says '
      'so, the new tape opens on the Calc chip and the equals key reads Ans '
      '(rule 4.9; decision tree row 318)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_five',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();

    await press(tester, 'calc_key_multiply');
    await settle(tester);

    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistoryCarriedForward('Calc 60ft²'),
        findRichText: true,
      ),
      findsOneWidget,
    );

    await press(tester, 'calc_key_four');
    await settle(tester);

    expect(
      find.textContaining(
        l10n.calculatorToastSavedToHistory,
        findRichText: true,
      ),
      findsNothing,
      reason: 'the next key closes the card and still does its job',
    );
    expect(bloc.state.tape.chips, hasLength(2));
    expect(bloc.state.equalsKeyId, CalculatorState.ansKey);
  });

  testWidgets('leaving the calculator banks the open tape: ✕ on a finished '
      'tape asks the router to close the page, and history holds the tape '
      'once the page is gone (Section 5.1, "Closes the calculator"; decision '
      'tree row 422, case 1)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    final router = FakeAppRouter();
    await pumpPage(tester, router: router, history: history);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_five',
      'calc_key_add',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    final finished = bloc.state.tape;

    await tester.tap(find.bySemanticsLabel(l10nOf(tester).closeButton));
    await tester.pump();
    expect(router.popCalls, 1);
    expect(history.sessions, isEmpty, reason: 'banked when the page goes');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(history.sessions.single.resultText, '10');
    expect(history.tapes.values.single, finished);
  });

  testWidgets('a key that would leave the chip being typed or edited '
      'incomplete shows the "Finish this value first" Alert with the number '
      '(Section 5.5)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    await settle(tester);

    expect(bloc.state.toast, const CalculatorFinishValueToast(value: '18'));
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsOneWidget);
    expect(
      find.text(l10n.calculatorToastFinishValueBody('18')),
      findsOneWidget,
    );
  });

  testWidgets('the red Alert sits above the key sheet, so the key it asks '
      'for still works and closes it, and no timer closes it (term 2.21; '
      'Section 5)', (tester) async {
    await pumpPage(tester);
    final displayBefore = tester.getRect(find.byType(CoreDisplayArea));
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    await settle(tester);
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsOneWidget);
    final alert = tester.getRect(
      find.byKey(const ValueKey('calculator_alert')),
    );
    final keyboard = tester.getRect(find.byType(CoreKeyboard));
    expect(alert.bottom, lessThanOrEqualTo(keyboard.top));
    final box = tester.getRect(find.byType(Toast));
    expect(
      keyboard.top - box.bottom,
      CoreSpacing.space1,
      reason: 'the box ends 4 px above the top edge of the key sheet',
    );
    expect(
      tester.getRect(find.byType(CoreDisplayArea)),
      displayBefore,
      reason:
          'on a tall phone the value is clear of the Alert, so the '
          'display does not scroll',
    );

    await tester.pump(const Duration(seconds: 10));
    expect(
      find.text(l10n.calculatorToastFinishValueTitle),
      findsOneWidget,
      reason: 'only its ✕ or the next key closes it',
    );

    await press(tester, 'calc_key_feet');
    await settle(tester);
    expect(bloc.state.valueText, '18ft');
    expect(bloc.state.toast, isNull);
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsNothing);
  });

  for (final size in const [Size(375, 667), Size(360, 640)]) {
    testWidgets(
      'on a ${size.width.toInt()} × ${size.height.toInt()} phone the red '
      'Alert is drawn over the display area: the key sheet keeps its place, '
      'nothing overflows, and the display scrolls so the value the Alert '
      'talks about sits above it, then scrolls back when the Alert closes '
      '(B2; term 2.21; rule 4.12)',
      (tester) async {
        final theme = createTestTheme();
        await pumpPage(tester, size: size, theme: theme);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(CoreKeyboard)),
        )!;
        final bigValue = bigValueOf('18', theme);
        final displayViewport = find.ancestor(
          of: find.byType(CoreDisplayArea),
          matching: find.byType(SingleChildScrollView),
        );
        final keyboardBefore = tester.getRect(find.byType(CoreKeyboard));
        final displayBefore = tester.getRect(find.byType(CoreDisplayArea));
        final viewportBefore = tester.getRect(displayViewport);
        for (final key in const [
          'calc_key_Length',
          'calc_key_one',
          'calc_key_eight',
          'calc_key_Width',
        ]) {
          await press(tester, key);
        }
        await settle(tester);
        expect(tester.takeException(), isNull, reason: 'no overflow');
        expect(find.text(l10n.calculatorToastFinishValueTitle), findsOneWidget);
        final keyboard = tester.getRect(find.byType(CoreKeyboard));
        expect(keyboard.top, keyboardBefore.top, reason: 'the keys stay put');
        expect(
          tester.getRect(find.byKey(const ValueKey('calc_key_zero'))).bottom,
          lessThanOrEqualTo(size.height),
          reason: 'the bottom key row stays inside the screen',
        );
        final box = tester.getRect(find.byType(Toast));
        expect(keyboard.top - box.bottom, CoreSpacing.space1);
        expect(
          tester.getRect(displayViewport),
          viewportBefore,
          reason: 'the display keeps its place and height under the Alert',
        );
        final value = tester.getRect(bigValue);
        expect(
          value.overlaps(box),
          isFalse,
          reason: 'the Alert does not cover the value: $value under $box',
        );
        expect(value.bottom, lessThanOrEqualTo(box.top));
        expect(
          value.center.dy,
          greaterThan(viewportBefore.top),
          reason: 'the value is still on the screen',
        );

        await press(tester, 'calc_key_feet');
        await settle(tester);
        expect(find.byType(Toast), findsNothing);
        expect(
          tester.getRect(find.byType(CoreDisplayArea)),
          displayBefore,
          reason: 'the display is back where it was once the Alert closes',
        );
      },
    );
  }

  testWidgets('a refused key is announced to a screen reader every time it '
      'is raised, and a state that merely still holds it, a group reorder, '
      'announces nothing (rule 4.12)', (tester) async {
    final announced = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        if (message case {
          'type': 'announce',
          'data': {'message': final String text},
        }) {
          announced.add(text);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
    );
    await pumpPage(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_Width',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    await settle(tester);

    expect(announced, [
      l10n.calculatorToastFinishValueBody('18'),
      l10n.calculatorToastFinishValueBody('18'),
    ]);

    blocOf(
      tester,
    ).add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
    await settle(tester);

    expect(blocOf(tester).state.toast, isNotNull);
    expect(announced, hasLength(2));
  });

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

  testWidgets('the same guard raised twice shows its toast twice: a key '
      'refused the same way is never silently dead (rule 4.12)', (
    tester,
  ) async {
    await pumpPage(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    await settle(tester);
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsOneWidget);

    await tester.tap(find.byKey(const Key('toast_close_button')));
    await settle(tester);
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsNothing);

    await press(tester, 'calc_key_Width');
    await settle(tester);

    expect(find.text(l10n.calculatorToastFinishValueTitle), findsOneWidget);
  });

  testWidgets('a state that merely still holds the toast does not show it '
      'again: reordering the groups after the guard shows nothing', (
    tester,
  ) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_Length',
      'calc_key_one',
      'calc_key_eight',
      'calc_key_Width',
    ]) {
      await press(tester, key);
    }
    await settle(tester);
    await tester.tap(find.byKey(const Key('toast_close_button')));
    await settle(tester);
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsNothing);

    bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
    await settle(tester);

    expect(bloc.state.toast, const CalculatorFinishValueToast(value: '18'));
    expect(find.text(l10n.calculatorToastFinishValueTitle), findsNothing);
  });

  testWidgets('a tap on a closed bracket reopens it with the "Editing this '
      'group" message, the other chips wait, and the answer reads a dash '
      '(Section 7, walkthrough 12.8)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_three',
      'calc_key_multiply',
      'calc_key_four',
      'calc_key_paren',
      'calc_key_multiply',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(bloc.state.valueText, '70');

    CoreCalculatorChip chipAt(int index) => tester.widget<CoreCalculatorChip>(
      find.byKey(ValueKey('calc_chip_$index')),
    );
    final bracket = find.byKey(const ValueKey('calc_chip_1'));
    expect(chipAt(1).type, CoreCalculatorChipType.bracketClosed);
    await tester.tap(bracket);
    await settle(tester);

    expect(bloc.state.tape.openBracketIndex, 1);
    expect(find.text(l10n.calculatorToastEditingGroup), findsOneWidget);
    expect(chipAt(1).type, CoreCalculatorChipType.bracketOpen);
    expect(chipAt(1).inert, isFalse);
    expect(chipAt(3).value, '—');
    expect(chipAt(3).inert, isTrue);

    await press(tester, 'calc_key_paren');
    await settle(tester);
    expect(bloc.state.tape.openBracket, isNull);
    expect(chipAt(3).value, '70');
  });

  testWidgets('"Editing this group" has no timer: it stays until its Close '
      'action or the next key, and it closes with the bracket (Section 5.6; '
      'nit 2)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_three',
      'calc_key_paren',
    ]) {
      await press(tester, key);
    }
    final bracket = find.byKey(const ValueKey('calc_chip_1'));
    await tester.tap(bracket);
    await settle(tester);
    expect(find.text(l10n.calculatorToastEditingGroup), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    expect(find.text(l10n.calculatorToastEditingGroup), findsOneWidget);

    await tester.tap(find.byKey(const Key('toast_action_button')));
    await settle(tester);
    expect(find.text(l10n.calculatorToastEditingGroup), findsNothing);
    expect(bloc.state.tape.openBracketIndex, 1);

    await tester.tap(bracket);
    await settle(tester);
    expect(bloc.state.tape.openBracket, isNull);
    await tester.tap(bracket);
    await settle(tester);
    expect(find.text(l10n.calculatorToastEditingGroup), findsOneWidget);
    await press(tester, 'calc_key_paren');
    await settle(tester);
    expect(find.text(l10n.calculatorToastEditingGroup), findsNothing);
  });

  testWidgets('a tap on the reopened bracket itself closes it, as the '
      'bracket key does, and the answer after it comes back', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_three',
      'calc_key_paren',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await settle(tester);
    expect(bloc.state.valueText, '5');

    final bracket = find.byKey(const ValueKey('calc_chip_1'));
    await tester.tap(bracket);
    await settle(tester);
    expect(bloc.state.tape.openBracketIndex, 1);

    await tester.tap(bracket);
    await settle(tester);

    expect(bloc.state.tape.openBracket, isNull);
    expect(
      tester
          .widget<CoreCalculatorChip>(find.byKey(const ValueKey('calc_chip_2')))
          .value,
      '5',
    );
  });

  group('T2a 1/2: the keypad folds to show the detail panel (Section 1.4, '
      'term 2.17)', () {
    const panel = Key('calculator_detail_panel');
    const firstDigit = ValueKey('calc_key_one');

    final names = AppLocalizationsEn();
    final hideKeypad = names.calculatorKeypadHandleHideSemantics;
    final showKeypad = names.calculatorKeypadHandleShowSemantics;

    Finder handle() =>
        find.bySemanticsLabel(RegExp('^($hideKeypad|$showKeypad)\$'));

    Finder inPanel(String text) =>
        find.descendant(of: find.byKey(panel), matching: find.text(text));

    Future<void> acceptAreaOf20ftBy9ft(WidgetTester tester) async {
      for (final key in const [
        'calc_key_Length',
        'calc_key_two',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_Height',
        'calc_key_nine',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
    }

    testWidgets('a tap on the handle folds the keypad and shows the tiles '
        'of what Area 180ft² left unasked: Diagonal 21.93ft and Perimeter '
        '58ft (walkthrough 11.3, decision tree row 224)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await acceptAreaOf20ftBy9ft(tester);
      expect(find.byKey(panel), findsNothing);
      expect(find.text(l10n.calculatorDetailDimensionsTitle), findsNothing);

      await tester.tap(handle());
      await settle(tester);

      expect(find.text(l10n.calculatorDetailDimensionsTitle), findsOneWidget);
      expect(find.text(l10n.calculatorDetailExpandButton), findsOneWidget);
      expect(inPanel(l10n.calculatorAnswerDiagonal), findsOneWidget);
      expect(inPanel('21.93ft'), findsOneWidget);
      expect(inPanel(l10n.calculatorAnswerPerimeter), findsOneWidget);
      expect(inPanel('58ft'), findsOneWidget);
      expect(inPanel(l10n.calculatorAnswerArea), findsNothing);
      expect(
        inPanel(CoreGeometryArea.defaultAttachmentsTitleLabel),
        findsNothing,
        reason: 'the detail panel of Section 1.4 has no attachments',
      );
      expect(find.byKey(firstDigit).hitTestable(), findsNothing);
    });

    testWidgets('the display settling on a stage reaches the bloc through '
        'the page callback: pulled down it takes the panel\'s room back, '
        'pushed back it gives it up again (Sections 1.4 and 1.6; CA-1091)', (
      tester,
    ) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      await acceptAreaOf20ftBy9ft(tester);
      await tester.tap(handle());
      await settle(tester);
      expect(find.byKey(panel), findsOneWidget);

      void settleOn(DisplayAreaStage stage) {
        final onStageChanged = tester
            .widget<CoreDisplayArea>(find.byType(CoreDisplayArea))
            .onStageChanged;
        expect(onStageChanged, isNotNull);
        onStageChanged!(stage);
      }

      settleOn(DisplayAreaStage.expandedCurrent);
      await settle(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
      expect(bloc.state.isKeypadFolded, isTrue);
      expect(find.byKey(panel), findsNothing);

      settleOn(DisplayAreaStage.collapsed);
      await settle(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(find.byKey(panel), findsOneWidget);
    });

    testWidgets('under the fold the strip sits right below the display and '
        'the panel right below the strip', (tester) async {
      await pumpPage(tester);
      await acceptAreaOf20ftBy9ft(tester);
      await tester.tap(handle());
      await settle(tester);

      final display = tester.getRect(find.byType(CoreDisplayArea));
      final strip = tester.getRect(find.byType(CoreSuggestionArea));
      final detail = tester.getRect(find.byKey(panel));
      expect(strip.top, display.bottom);
      expect(detail.top, strip.bottom);
      expect(
        detail.bottom,
        tester.getRect(find.byType(CoreKeyboard)).top,
        reason: 'the panel takes the room left above the folded keys, no more',
      );
    });

    testWidgets('folding and unfolding leave the tape, the label and the '
        'value as they were, and unfolding brings the keys back (decision '
        'tree row 227, case 1)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await acceptAreaOf20ftBy9ft(tester);
      final bloc = blocOf(tester);
      final accepted = bloc.state;

      await tester.tap(handle());
      await settle(tester);
      expect(bloc.state.isKeypadFolded, isTrue);
      expect(bloc.state.copyWith(isKeypadFolded: false), equals(accepted));
      expect(find.text(l10n.calculatorAnswerArea), findsWidgets);
      expect(find.text('180ft²'), findsWidgets);

      await tester.tap(handle());
      await settle(tester);
      expect(bloc.state, equals(accepted));
      expect(find.byKey(panel), findsNothing);
      expect(find.text(l10n.calculatorDetailDimensionsTitle), findsNothing);

      await press(tester, 'calc_key_one');
      expect(bloc.state.valueText, '1');
    });

    testWidgets('a screen reader reads the handle as "Hide keypad" while '
        'the keys are up and "Show keypad" while the keypad is folded, and '
        'as "Hide keypad" again once it is unfolded (Section 1.4, decision '
        'tree row 412; CA-1535)', (tester) async {
      await pumpPage(tester);
      await acceptAreaOf20ftBy9ft(tester);
      expect(find.bySemanticsLabel(hideKeypad), findsOneWidget);
      expect(find.bySemanticsLabel(showKeypad), findsNothing);

      await tester.tap(handle());
      await settle(tester);
      expect(find.bySemanticsLabel(showKeypad), findsOneWidget);
      expect(find.bySemanticsLabel(hideKeypad), findsNothing);

      await tester.tap(handle());
      await settle(tester);
      expect(find.bySemanticsLabel(hideKeypad), findsOneWidget);
      expect(find.bySemanticsLabel(showKeypad), findsNothing);
    });

    testWidgets('a drag on the handle renames it as a tap does: "Show '
        'keypad" after a drag down and "Hide keypad" after a drag up '
        '(Section 1.4, decision tree row 412; CA-1535)', (tester) async {
      await pumpPage(tester);
      await acceptAreaOf20ftBy9ft(tester);

      await tester.fling(handle(), const Offset(0, 200), 1000);
      await settle(tester);
      expect(find.bySemanticsLabel(showKeypad), findsOneWidget);
      expect(find.bySemanticsLabel(hideKeypad), findsNothing);

      await tester.fling(handle(), const Offset(0, -200), 1000);
      await settle(tester);
      expect(find.bySemanticsLabel(hideKeypad), findsOneWidget);
      expect(find.bySemanticsLabel(showKeypad), findsNothing);
    });

    testWidgets('a drag down on the handle folds the keypad and a drag up '
        'unfolds it', (tester) async {
      await pumpPage(tester);
      await acceptAreaOf20ftBy9ft(tester);

      await tester.fling(handle(), const Offset(0, 200), 1000);
      await settle(tester);
      expect(find.byKey(panel), findsOneWidget);
      expect(find.byKey(firstDigit).hitTestable(), findsNothing);

      await tester.fling(handle(), const Offset(0, -200), 1000);
      await settle(tester);
      expect(find.byKey(panel), findsNothing);
      expect(find.byKey(firstDigit).hitTestable(), findsOneWidget);
    });

    testWidgets('a value still being typed keeps its label and value under '
        'the fold, and its shape gives the tiles (decision tree row 227, '
        'case 2: Radius 6ft)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      final bloc = blocOf(tester)
        ..add(const CalculatorKeySelected('Radius'))
        ..add(const CalculatorDigitPressed('6'))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      final typed = bloc.state;

      await tester.tap(handle());
      await settle(tester);

      expect(bloc.state.isKeypadFolded, isTrue);
      expect(bloc.state.copyWith(isKeypadFolded: false), equals(typed));
      expect(bloc.state.labelKeyId, 'Radius');
      expect(bloc.state.valueText, '6ft');
      expect(inPanel(l10n.calculatorKeyDiameter), findsOneWidget);
      expect(inPanel('12ft'), findsOneWidget);
    });

    testWidgets('the tiles follow the tape while the keypad stays folded: '
        'an answer accepted from the strip leaves them', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await acceptAreaOf20ftBy9ft(tester);
      await tester.tap(handle());
      await settle(tester);
      expect(inPanel(l10n.calculatorAnswerDiagonal), findsOneWidget);

      final bloc = blocOf(tester);
      bloc.add(
        CalculatorSuggestionAccepted(
          bloc.state.suggestions.firstWhere(
            (chip) => chip.key == DeterministicRules.diagonalKey,
          ),
        ),
      );
      await settle(tester);

      expect(bloc.state.labelKeyId, DeterministicRules.diagonalKey);
      expect(inPanel(l10n.calculatorAnswerDiagonal), findsNothing);
      expect(inPanel(l10n.calculatorAnswerPerimeter), findsOneWidget);
    });

    testWidgets('a tape with nothing to work out folds to no panel', (
      tester,
    ) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await press(tester, 'calc_key_one');
      await press(tester, 'calc_key_two');

      await tester.tap(handle());
      await settle(tester);

      expect(find.byKey(firstDigit).hitTestable(), findsNothing);
      expect(find.byKey(panel), findsNothing);
      expect(find.text(l10n.calculatorDetailDimensionsTitle), findsNothing);
    });

    testWidgets('while the display area is pulled open the panel gives its '
        'room back, and it returns when the display closes', (tester) async {
      await pumpPage(tester);
      for (final key in const [
        'calc_key_Length',
        'calc_key_two',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_Height',
        'calc_key_nine',
        'calc_key_feet',
        'calc_key_add',
        'calc_key_one',
        'calc_key_add',
        'calc_key_one',
        'calc_key_add',
        'calc_key_one',
        'calc_key_add',
        'calc_key_one',
      ]) {
        await press(tester, key);
      }
      await tester.tap(handle());
      await settle(tester);
      expect(find.byKey(panel), findsOneWidget);

      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, 100),
        1000,
      );
      await settle(tester);
      expect(find.byKey(panel), findsNothing);

      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, -100),
        1000,
      );
      await settle(tester);
      expect(find.byKey(panel), findsOneWidget);
    });

    testWidgets('the tiles open on Expand and close on Collapse, both '
        'named from l10n', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await acceptAreaOf20ftBy9ft(tester);
      await tester.tap(handle());
      await settle(tester);
      expect(find.text(l10n.calculatorDetailExpandButton), findsOneWidget);
      expect(find.text(l10n.calculatorDetailCollapseButton), findsNothing);

      await tester.tap(find.text(l10n.calculatorDetailExpandButton));
      await settle(tester);
      expect(find.text(l10n.calculatorDetailExpandButton), findsNothing);
      expect(find.text(l10n.calculatorDetailCollapseButton), findsOneWidget);

      await tester.tap(find.text(l10n.calculatorDetailCollapseButton));
      await settle(tester);
      expect(find.text(l10n.calculatorDetailExpandButton), findsOneWidget);
    });
  });

  group('T2a 2/3: the sheet table of the detail panel (Section 1.4, '
      '"sheet sizes with the count for each")', () {
    const panel = Key('calculator_detail_panel');
    const sheetTableId = 'sheet-quantities';

    Finder handle() => find.bySemanticsLabel(
      AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
    );

    Finder inPanel(String text) =>
        find.descendant(of: find.byKey(panel), matching: find.text(text));

    Future<void> typeAndFold(WidgetTester tester, List<String> keys) async {
      for (final key in keys) {
        await press(tester, key);
      }
      await settle(tester);
      await tester.tap(handle());
      await settle(tester);
    }

    const area180Typed = [
      'calc_key_one',
      'calc_key_eight',
      'calc_key_zero',
      'calc_key_feet',
      'calc_key_feet',
    ];

    testWidgets('after Area 180ft² the folded panel shows the sheet table: '
        'one row per stored size with its count (walkthrough 11.3)', (
      tester,
    ) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      for (final key in const [
        'calc_key_Length',
        'calc_key_two',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_Height',
        'calc_key_nine',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await typeAndFold(tester, const []);

      expect(inPanel(l10n.calculatorSheetTableTitle('180ft²')), findsOneWidget);
      expect(inPanel(l10n.calculatorSheetTableSizeColumn), findsOneWidget);
      expect(inPanel(l10n.calculatorSheetTableCountColumn), findsOneWidget);
      for (final (size, count) in const [
        ('48in x 96in', '5.63'),
        ('48in x 108in', '5.00'),
        ('48in x 120in', '4.50'),
      ]) {
        expect(inPanel(size), findsOneWidget);
        expect(inPanel(count), findsOneWidget);
      }
    });

    testWidgets('a typed 180ft² has no tiles to show but folds to the sheet '
        'table', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await typeAndFold(tester, area180Typed);

      expect(find.byKey(panel), findsOneWidget);
      expect(inPanel(l10n.calculatorSheetTableTitle('180ft²')), findsOneWidget);
      expect(inPanel('48in x 96in'), findsOneWidget);
    });

    testWidgets('the trash button deletes a row: it leaves the table and its '
        'chip leaves the strip, and the value stays', (tester) async {
      await pumpPage(tester);
      await typeAndFold(tester, area180Typed);
      final bloc = blocOf(tester);
      final tape = bloc.state.tape;
      Finder onTheStrip108() => find.descendant(
        of: find.byType(CoreSuggestionArea),
        matching: find.textContaining('48in x 108in', findRichText: true),
      );
      expect(onTheStrip108(), findsOneWidget);

      await tester.tap(
        find.byKey(
          CoreGeometryArea.deleteRowKey(sheetTableId, 'sheet_48x108in'),
        ),
      );
      await settle(tester);

      expect(inPanel('48in x 108in'), findsNothing);
      expect(inPanel('48in x 96in'), findsOneWidget);
      expect(inPanel('48in x 120in'), findsOneWidget);
      expect(onTheStrip108(), findsNothing);
      expect(bloc.state.tape, tape);
    });

    testWidgets('a full swipe deletes a row and the table redraws without it '
        '(Section 1.4: "swiped to delete")', (tester) async {
      await pumpPage(tester);
      await typeAndFold(tester, area180Typed);

      await tester.drag(inPanel('48in x 120in'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(inPanel('48in x 120in'), findsNothing);
      expect(inPanel('48in x 96in'), findsOneWidget);
    });

    testWidgets('swiping the first of two rows with one size removes that row '
        'alone: the other stays on the table and no error is thrown (B1)', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await tester.runAsync(() async {
        final sheets = await stores
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;
        await stores.addSize(sheets.first);
      });
      await pumpPage(tester, stores: stores);
      await typeAndFold(tester, area180Typed);
      expect(inPanel('48in x 96in'), findsNWidgets(2));

      await tester.drag(
        find.ancestor(
          of: find.byKey(
            CoreGeometryArea.deleteRowKey(sheetTableId, 'sheet_48x96in'),
          ),
          matching: find.byType(Dismissible),
        ),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(inPanel('48in x 96in'), findsOneWidget);
      expect(inPanel('48in x 108in'), findsOneWidget);
      expect(inPanel('48in x 120in'), findsOneWidget);
    });
  });

  group('T2a 3/3: "+ Add size" opens the size editor (Section 1.4; term '
      '2.18; walkthrough 11.4)', () {
    const panel = Key('calculator_detail_panel');

    Finder handle() => find.bySemanticsLabel(
      AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
    );

    Finder inPanel(String text) =>
        find.descendant(of: find.byKey(panel), matching: find.text(text));

    Finder inEditor(Finder finder) => find.descendant(
      of: find.byType(CoreValueEditorSheet),
      matching: finder,
    );

    Future<void> foldOn180SquareFeet(WidgetTester tester) async {
      for (final key in const [
        'calc_key_one',
        'calc_key_eight',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      await settle(tester);
      await tester.tap(handle());
      await settle(tester);
    }

    Future<void> typeInEditor(WidgetTester tester, List<String> keys) async {
      for (final key in keys) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
    }

    Future<void> openAddSize(WidgetTester tester) async {
      await tester.tap(
        find.bySemanticsLabel(l10nOf(tester).calculatorSheetTableAddButton),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Add size opens the editor titled Add size with Length and '
        'Width fields and an Add key', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      await openAddSize(tester);

      expect(
        inEditor(find.text(l10n.calculatorSheetTableAddButton)),
        findsOneWidget,
      );
      expect(
        inEditor(find.text('${l10n.calculatorSizeEditorLengthField}*')),
        findsOneWidget,
      );
      expect(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
        findsOneWidget,
      );
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorAddButton)),
        findsOneWidget,
      );
    });

    testWidgets('4 [Feet], the Width field, 12 [Feet] and Add put 48in x '
        '144in at 3.75 at the end of the table, and Area 180ft² stays', (
      tester,
    ) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final tape = blocOf(tester).state.tape;

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(inPanel('48in x 144in'), findsOneWidget);
      expect(inPanel('3.75'), findsOneWidget);
      expect(blocOf(tester).state.tape, tape);
    });

    testWidgets('a size of zero is refused on Add: the field says "Size must '
        'be more than zero.", the editor stays and nothing is added (term '
        '2.16)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_zero', 'calc_key_feet']);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorSizeError)),
        findsWidgets,
      );
      expect(bloc.state.sizeTable!.rows, hasLength(3));
    });

    testWidgets('a unit pressed twice is named under its own field: Length '
        'says Length and Width says Width (B6; term 2.16)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      const feetTwice = [
        'calc_key_four',
        'calc_key_feet',
        'calc_key_four',
        'calc_key_feet',
      ];

      await openAddSize(tester);
      await typeInEditor(tester, feetTwice);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, feetTwice);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      for (final field in ['Length', 'Width']) {
        expect(
          inEditor(
            find.text(
              '$field has Feet twice. Press ⌫ to remove the second Feet. '
              'Then press Inch for 4ft 4in.',
            ),
          ),
          findsOneWidget,
          reason: field,
        );
      }
      expect(bloc.state.sizeTable!.rows, hasLength(3));
    });

    // With the test font's wider glyphs a sheet-count chip does not fit
    // the collapsed row at phone width, and the strip hides it.
    const wideEnoughForASheetChip = Size(800, 844);

    Future<void> acceptFirstSheetCount(WidgetTester tester) async {
      for (final key in const [
        'calc_key_one',
        'calc_key_eight',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      await settle(tester);
      await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
      await tester.pump();
      // A tapped chip keeps its highlight for a second.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    Future<void> openSizePill(WidgetTester tester) async {
      await tester.tap(find.byKey(CoreDisplayArea.dependentKeyTestKey(0)));
      await tester.pumpAndSettle();
    }

    testWidgets('the Sheet size pill opens the editor titled Edit size on '
        'the stored size, with an Update key (T2b, CA-1096; Section 1.5; '
        'walkthrough 19.1, step 11; row 222)', (tester) async {
      await pumpPage(tester, size: wideEnoughForASheetChip);
      final l10n = l10nOf(tester);
      await acceptFirstSheetCount(tester);

      await openSizePill(tester);

      expect(
        inEditor(find.text(l10n.calculatorSizeEditorEditTitle)),
        findsOneWidget,
      );
      expect(inEditor(find.text('48Inch')), findsOneWidget);
      expect(inEditor(find.text('96Inch')), findsOneWidget);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorUpdateButton)),
        findsOneWidget,
      );
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorAddButton)),
        findsNothing,
      );
    });

    testWidgets('the Width field retyped as 100 [Inch] and Update make the '
        'count again in place: 5.40 Sheets with the pill Sheet size: 48in x '
        '100in (walkthrough 19.1, steps 12 to 16; row 220)', (tester) async {
      await pumpPage(tester, size: wideEnoughForASheetChip);
      final l10n = l10nOf(tester);
      await acceptFirstSheetCount(tester);

      await openSizePill(tester);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_clearAll',
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      final display = tester.widget<CoreDisplayArea>(
        find.byType(CoreDisplayArea),
      );
      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(display.value, l10n.calculatorValueSheets('5.40'));
      expect(display.dependentKeys.single.value, '48in x 100in');
      expect(
        blocOf(tester).state.sizeTable!.rows.first.sizeText,
        '48in x 100in',
      );
    });

    testWidgets('the editor swiped down, or closed by a tap above it, '
        'changes nothing: the count and its pill stay (Section 1.5)', (
      tester,
    ) async {
      await pumpPage(tester, size: wideEnoughForASheetChip);
      final l10n = l10nOf(tester);
      await acceptFirstSheetCount(tester);
      final tape = blocOf(tester).state.tape;

      await openSizePill(tester);
      await tester.drag(
        inEditor(find.text(l10n.calculatorSizeEditorEditTitle)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoreValueEditorSheet), findsNothing);

      await openSizePill(tester);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(blocOf(tester).state.tape, tape);
      expect(
        tester
            .widget<CoreDisplayArea>(find.byType(CoreDisplayArea))
            .dependentKeys
            .single
            .value,
        '48in x 96in',
      );
    });

    testWidgets('closing the editor without Add adds nothing', (tester) async {
      await pumpPage(tester);
      await foldOn180SquareFeet(tester);

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(blocOf(tester).state.sizeTable!.rows, hasLength(3));
    });
  });
  group('U2 (CA-1098): the three-stage history swipe on the display '
      '(Section 1.6, rule 4.13; walkthrough 13.3; decision tree row 322)', () {
    const previousSection = Key('display_area_previous_section');

    Future<void> type(WidgetTester tester, List<String> keys) async {
      for (final key in keys) {
        await press(tester, key);
      }
    }

    Future<void> swipeDown(WidgetTester tester) async {
      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, 300),
        1000,
      );
      await settle(tester);
    }

    Future<void> swipeUp(WidgetTester tester) async {
      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, -300),
        1000,
      );
      await settle(tester);
    }

    CoreDisplayArea displayOf(WidgetTester tester) =>
        tester.widget<CoreDisplayArea>(find.byType(CoreDisplayArea));

    /// The history arrives behind the bank on the next pumps; a test that
    /// subscribes after it came would wait for ever, so the state is read
    /// first.
    Future<void> historyArrives(
      WidgetTester tester,
      CalculatorBloc bloc,
    ) async {
      if (bloc.state.history.isNotEmpty) return;
      await tester.runAsync(
        () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
      );
    }

    testWidgets('a banked tape is a previous session the display area gets '
        'from the state: its chips, its result and "Today" (Section 1.6, '
        '"Session card")', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      expect(displayOf(tester).previousSessions, isEmpty);

      await type(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
        'calc_key_multiply',
        'calc_key_five',
        'calc_key_feet',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_nine');
      await historyArrives(tester, bloc);
      await settle(tester);

      final session = displayOf(tester).previousSessions.single;
      expect(session.id, 'session-1');
      expect(session.dateLabel, l10n.calculatorHistoryToday);
      expect(session.value, '60ft²');
      expect(
        [for (final chip in session.chipsList) chip.value],
        ['12ft', '×5ft', '60ft²'],
      );
      expect(
        [for (final chip in session.chipsList) chip.label],
        [null, null, l10n.calculatorResultCalc],
      );
    });

    testWidgets('S23: on a tape over two rows tall each swipe down goes one '
        'stage further — the whole tape, the earlier session peeking above '
        'it, full-screen history — and each swipe up walks back (row 322)', (
      tester,
    ) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await type(tester, const [
        'calc_key_one',
        'calc_key_add',
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
        'calc_key_add',
        'calc_key_four',
        'calc_key_add',
        'calc_key_five',
        'calc_key_add',
        'calc_key_six',
      ]);
      await historyArrives(tester, bloc);
      await settle(tester);
      expect(bloc.state.chipsList.length, greaterThan(5));
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(find.byKey(previousSection), findsNothing);

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
      expect(find.byKey(previousSection), findsNothing);

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(find.byKey(previousSection), findsOneWidget);
      expect(find.text('5'), findsWidgets);

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      expect(find.byKey(previousSection), findsOneWidget);

      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(find.byKey(previousSection), findsNothing);
    });

    testWidgets('a short tape skips the first stage: the first swipe peeks '
        'at the earlier session and the second opens the list (rule 4.13)', (
      tester,
    ) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_nine');
      await historyArrives(tester, bloc);
      await settle(tester);
      expect(bloc.state.chipsList.length, lessThanOrEqualTo(5));

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(find.byKey(previousSection), findsOneWidget);

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);

      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
    });

    testWidgets('with nothing in history a swipe down leaves the display '
        'collapsed: CoreUI 0.106.0 opens the peek and the list only over a '
        'history that has something, and no previous section is drawn', (
      tester,
    ) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      expect(displayOf(tester).previousSessions, isEmpty);

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(find.byKey(previousSection), findsNothing);
    });

    Future<void> historyHolds(
      WidgetTester tester,
      CalculatorBloc bloc,
      int sessions,
    ) async {
      if (bloc.state.history.length == sessions) return;
      await tester.runAsync(
        () =>
            bloc.stream.firstWhere((state) => state.history.length == sessions),
      );
    }

    Future<void> bankLongTapeBehindOne(
      WidgetTester tester,
      CalculatorBloc bloc,
    ) async {
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await type(tester, const [
        'calc_key_one',
        'calc_key_add',
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
        'calc_key_add',
        'calc_key_four',
        'calc_key_add',
        'calc_key_five',
        'calc_key_add',
        'calc_key_six',
      ]);
      await historyArrives(tester, bloc);
      await settle(tester);
    }

    for (final (swipes, stage) in const [
      (1, DisplayAreaStage.expandedCurrent),
      (2, DisplayAreaStage.expandedPrevious),
    ]) {
      testWidgets('C at the ${stage.name} stage puts the display back to its '
          'closed stage and clears the tape, and the next swipe down starts '
          'from the first stage again (row 607)', (tester) async {
        final history = FakeCalculationSessionRepository();
        addTearDown(history.dispose);
        await pumpPage(tester, history: history);
        final bloc = blocOf(tester);
        await bankLongTapeBehindOne(tester, bloc);
        for (var swipe = 0; swipe < swipes; swipe++) {
          await swipeDown(tester);
        }
        expect(bloc.state.historyStage, stage);

        await press(tester, 'calc_key_clearAll');
        await settle(tester);

        expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
        expect(bloc.state.tape.isEmpty, isTrue);
        expect(find.byKey(previousSection), findsNothing);
        await swipeDown(tester);
        expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      });
    }

    testWidgets('Undo on the "Saved to history" card at the full-screen '
        'stage puts the display back to its closed stage and brings the '
        'tape back (row 607)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      await type(tester, const [
        'calc_key_one',
        'calc_key_add',
        'calc_key_one',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_nine');
      await historyHolds(tester, bloc, 2);
      await settle(tester);
      await swipeDown(tester);
      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);

      await tester.tap(
        find.text(l10n.calculatorUndoButton, findRichText: true),
      );
      await settle(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(bloc.state.valueText, '5');
      expect(find.byKey(previousSection), findsNothing);
      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
    });

    testWidgets('a session banked while the earlier session peeks leaves the '
        'stage where it was and joins the cards above the tape', (
      tester,
    ) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_nine');
      await historyArrives(tester, bloc);
      await settle(tester);
      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);

      bloc
        ..add(const CalculatorOperatorPressed(Operator.add))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorDigitPressed('4'));
      await historyHolds(tester, bloc, 2);
      await settle(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(displayOf(tester).previousSessions, hasLength(2));
    });

    Finder inPrevious(String text) => find.descendant(
      of: find.byKey(previousSection),
      matching: find.text(text),
    );

    Future<void> bankTwoSessions(
      WidgetTester tester,
      CalculatorBloc bloc,
    ) async {
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await type(tester, const [
        'calc_key_nine',
        'calc_key_add',
        'calc_key_one',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_four');
      await historyHolds(tester, bloc, 2);
      await settle(tester);
    }

    testWidgets('with two sessions banked the peek shows the newer one, the '
        'session just before the tape on screen (row 322)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await bankTwoSessions(tester, bloc);

      await swipeDown(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(inPrevious('+1'), findsOneWidget);
      expect(inPrevious('10'), findsWidgets);
      expect(inPrevious('+3'), findsNothing);
    });

    testWidgets('full-screen history lists the sessions oldest at the top '
        'and the newest beside the tape (Section 1.6)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await bankTwoSessions(tester, bloc);

      await swipeDown(tester);
      await swipeDown(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      expect(
        tester.getTopLeft(inPrevious('+3')).dy,
        lessThan(tester.getTopLeft(inPrevious('+1')).dy),
      );
    });

    const digitKeys = [
      'calc_key_one',
      'calc_key_two',
      'calc_key_three',
      'calc_key_four',
      'calc_key_five',
      'calc_key_six',
    ];

    for (final (chips, firstStage) in const [
      (5, DisplayAreaStage.expandedPrevious),
      (6, DisplayAreaStage.expandedCurrent),
    ]) {
      testWidgets('a tape of $chips chips takes ${firstStage.name} as its '
          'first stage: CoreUI 0.106.0 counts a tape of more than five chips '
          'as more than two rows tall (row 322)', (tester) async {
        final history = FakeCalculationSessionRepository();
        addTearDown(history.dispose);
        await pumpPage(tester, history: history);
        final bloc = blocOf(tester);
        await type(tester, const [
          'calc_key_two',
          'calc_key_add',
          'calc_key_three',
        ]);
        await tester.tap(find.byKey(CoreResultButton.testKey));
        await tester.pump();
        await type(
          tester,
          [
            for (final digit in digitKeys.take(chips)) ...[
              digit,
              'calc_key_add',
            ],
          ]..removeLast(),
        );
        await historyArrives(tester, bloc);
        await settle(tester);
        expect(bloc.state.chipsList, hasLength(chips));

        await swipeDown(tester);

        expect(bloc.state.historyStage, firstStage);
      });
    }
  });
}
