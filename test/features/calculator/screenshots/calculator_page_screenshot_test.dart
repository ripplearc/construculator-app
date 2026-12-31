import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

void main() {
  const size = Size(390, 844);
  const sheetSize = Size(390, 1100);
  const ratio = 1.0;
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCalculatorPage({
    required WidgetTester tester,
    required ThemeData theme,
    FakeCalculationSessionRepository? history,
    FakeTradeStoresRepository? stores,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: () =>
              calculatorBlocForTests(stores: stores, history: history),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  setUp(() async {
    await loadAppFontsAll();
  });

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  screenshotThemeGroups('CalculatorPage Screenshot Tests', (theme, suffix) {
    testWidgets('renders initial state correctly', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_initial$suffix.png',
        ),
      );
    });

    testWidgets('renders a tape with a result chip carried forward, a closed '
        'bracket chip, an input chip and an error chip, with the red Alert '
        'naming the two values that did not fit (Section 1.1, term 2.22; '
        'rule 4.9; decision tree row 598)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      final bloc = blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('3'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorOperatorPressed(Operator.add));
      // The + after a result banks the tape and carries Calc 6ft² forward
      // (rule 4.9). The card shows once history has the tape and the next
      // key closes it, so the tape is drawn without the card over it.
      await tester.pump();
      await tester.pump();
      expect(bloc.state.bankedTape, isNotNull);
      bloc
        ..add(const CalculatorControlActioned(ControlAction.paren))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorControlActioned(ControlAction.paren))
        ..add(const CalculatorOperatorPressed(Operator.add))
        ..add(const CalculatorDigitPressed('5'))
        ..add(const CalculatorUnitSelected(Unit.pound))
        ..add(const CalculatorEqualsPressed());
      await tester.pump();
      await tester.pump();

      expect(bloc.state.bankedTape, isNull);
      expect(
        [for (final chip in blocOf(tester).state.chipsList) chip.type],
        containsAll([
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.result,
          CoreCalculatorChipType.bracketClosed,
          CoreCalculatorChipType.error,
        ]),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_tape_chips$suffix.png',
        ),
      );
    });

    testWidgets('renders the red Alert "Length must be more than zero" '
        'over Calc -5ft after Fence, the tape unchanged (CA-1582; decision '
        'tree rows 407 and 466)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      final bloc = blocOf(tester)
        ..add(const CalculatorDigitPressed('5'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorOperatorPressed(Operator.subtract))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorGroupSelected(2))
        ..add(const CalculatorKeySelected('Fence'));
      await tester.pumpAndSettle();

      expect(bloc.state.toast, const CalculatorLengthMoreThanZeroToast());
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_length_more_than_zero$suffix.png',
        ),
      );
    });

    testWidgets('renders a strip note in its own slot: warning colour, Body '
        'Medium, the whole strip (Section 1.8; CA-1094)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      // The picture is taken on a finished value, Run 12ft, so the label
      // draws no typing dots: they are a Lottie file that loads in the
      // background, and a picture with them depends on which test ran
      // before this one. The note stays while the pitch does.
      blocOf(tester)
        ..add(const CalculatorKeySelected('Pitch'))
        ..add(const CalculatorDigitPressed('9'))
        ..add(const CalculatorDigitPressed('5'))
        ..add(const CalculatorKeySelected('Run'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.pump();

      expect(
        blocOf(tester).state.displayLabel,
        isA<CalculatorDisplayLabel>().having(
          (label) => label.isTyping,
          'isTyping',
          isFalse,
        ),
      );
      expect(
        blocOf(tester).state.stripNote,
        const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_strip_note$suffix.png',
        ),
      );
    });

    testWidgets('renders an open bracket chip with the chips before it dimmed '
        '(term 2.22)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorOperatorPressed(Operator.add))
        ..add(const CalculatorControlActioned(ControlAction.paren))
        ..add(const CalculatorDigitPressed('3'))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('4'));
      await tester.pump();
      await tester.pump();

      expect(
        blocOf(tester).state.chipsList.last.type,
        CoreCalculatorChipType.bracketOpen,
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_tape_open_bracket$suffix.png',
        ),
      );
    });

    testWidgets('renders a setting sheet over the page', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      BlocProvider.of<CalculatorBloc>(
        tester.element(find.byType(CoreKeyboard)),
      ).add(
        const CalculatorSettingSheetOpened(
          CalculatorSetting.fractionResolution,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(CalculatorPage.settingUpdateKey), findsOneWidget);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_setting_sheet$suffix.png',
        ),
      );
    });

    testWidgets('renders the "Saved to history" card with the result it '
        'took, Undo and View, under a clean tape (Section 1.7, term 2.19)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      final bloc = blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('5'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed());
      await tester.pump();
      // The bank itself clears the display in U1 (CA-1097); here the
      // computed tape is banked over a display C has cleared.
      final banked = bloc.state.tape;
      bloc.add(const CalculatorControlActioned(ControlAction.clearAll));
      await tester.pump();
      bloc.add(CalculatorSessionBanked(banked));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_saved_to_history$suffix.png',
        ),
      );
    });

    testWidgets('renders the earlier session peeking above the current tape '
        'after one swipe down on a short tape, and the full-screen history '
        'after a second (Section 1.6, rule 4.13; walkthrough 13.3; U2)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpCalculatorPage(tester: tester, theme: theme, history: history);

      final bloc = blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('5'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorDigitPressed('9'));
      if (bloc.state.history.isEmpty) {
        await tester.runAsync(
          () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
        );
      }
      // the card the bank raised is closed, so the stages are drawn alone
      bloc.add(const CalculatorToastClosed());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_history_peek$suffix.png',
        ),
      );

      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_history_full_screen$suffix.png',
        ),
      );
    });

    testWidgets('renders the whole tape after one swipe down on a tape over '
        'two rows tall (Section 1.6, rule 4.13; walkthrough 13.3; U2)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpCalculatorPage(tester: tester, theme: theme, history: history);

      final bloc = blocOf(tester)
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorOperatorPressed(Operator.add))
        ..add(const CalculatorDigitPressed('3'))
        ..add(const CalculatorEqualsPressed());
      for (final value in const [
        '1250',
        '2500',
        '3750',
        '5000',
        '6250',
        '7500',
        '8750',
        '9999',
        '1125',
      ]) {
        for (final digit in value.split('')) {
          bloc.add(CalculatorDigitPressed(digit));
        }
        bloc.add(const CalculatorOperatorPressed(Operator.add));
      }
      bloc.add(const CalculatorDigitPressed('6'));
      if (bloc.state.history.isEmpty) {
        await tester.runAsync(
          () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
        );
      }
      // the card the bank raised is closed, so the stage is drawn alone
      bloc.add(const CalculatorToastClosed());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.fling(
        find.byType(CoreDisplayArea),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_history_whole_tape$suffix.png',
        ),
      );
    });

    testWidgets('renders a chip reopened by a tap with the result after it '
        'dashed (rule 4.8)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorKeySelected('Width'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorChipTapped(1));
      await tester.pump();
      await tester.pump();

      expect(
        [for (final chip in blocOf(tester).state.chipsList) chip.type],
        [
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.active,
          CoreCalculatorChipType.dashed,
        ],
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_tape_editing$suffix.png',
        ),
      );
    });

    testWidgets(
      'renders a bracket reopened in the middle of a calculation: the '
      'chips around it wait and the answer reads a dash (Section 7)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);
        await pumpCalculatorPage(tester: tester, theme: theme);

        blocOf(tester)
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorChipTapped(1));
        await tester.pump();
        await tester.pump();

        expect(blocOf(tester).state.tape.openBracketIndex, 1);
        expect(blocOf(tester).state.chipsList.last.value, '—');
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile(
            'goldens/calculator_page/${size.width}x${size.height}/calculator_page_tape_bracket_reopened$suffix.png',
          ),
        );
      },
    );

    testWidgets('renders the "View all" sheet over the page', (tester) async {
      tester.view.physicalSize = sheetSize;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      await tester.tap(find.text(AppLocalizationsEn().calculatorViewAllButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${sheetSize.width}x${sheetSize.height}/calculator_page_view_all_sheet$suffix.png',
        ),
      );
    });

    testWidgets('renders the "View all" sheet with the groups in a dragged '
        'order (Section 1.5)', (tester) async {
      tester.view.physicalSize = sheetSize;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(
        tester,
      ).add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
      await tester.pump();
      await tester.tap(find.text(AppLocalizationsEn().calculatorViewAllButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        tester
            .widget<CoreKeyboard>(find.byType(CoreKeyboard))
            .allGroups
            .first
            .name
            .id,
        CalculatorGroupId.trigonometry,
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${sheetSize.width}x${sheetSize.height}/calculator_page_view_all_sheet_reordered$suffix.png',
        ),
      );
    });

    testWidgets('renders the detail panel under the folded keypad: the '
        'tiles of what Area 180ft² left unasked and the sheet table (Section '
        '1.4, walkthrough 11.3)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorKeySelected('Height'))
        ..add(const CalculatorDigitPressed('9'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed());
      await tester.pump();
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        [for (final tile in blocOf(tester).state.dimensions) tile.key],
        [DeterministicRules.diagonalKey, DeterministicRules.perimeterKey],
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_detail_panel$suffix.png',
        ),
      );
    });

    testWidgets('renders an accepted sheet count on the tape: Area 180ft² '
        'followed by Number of sheets 5.63 Sheets with its Sheet size pill, '
        'and the other sizes left on the strip (Section 9; rule 4.7; '
        'walkthrough 15.2)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      final bloc = blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorKeySelected('Height'))
        ..add(const CalculatorDigitPressed('9'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed());
      await tester.pump();
      await tester.pump();
      final count = bloc.state.suggestions.first;
      expect(count.kind, CalculatorSuggestionKind.materialCount);
      bloc.add(CalculatorSuggestionAccepted(count));
      await tester.pump();
      await tester.pump();

      expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
      expect(bloc.state.valueText, '5.63');
      expect(bloc.state.dependentKeys, hasLength(1));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_sheet_count_accepted$suffix.png',
        ),
      );
    });

    testWidgets('renders the size editor opened from "+ Add size" over the '
        'folded keypad, 4 [Feet] typed in Length (Section 1.5; walkthrough '
        '11.4)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorSheetTableAddButton,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      for (final key in const ['calc_key_four', 'calc_key_feet']) {
        await tester.tap(
          find.descendant(
            of: find.byType(CoreValueEditorSheet),
            matching: find.byKey(ValueKey(key)),
          ),
        );
        await tester.pump();
      }

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_add_size_editor$suffix.png',
        ),
      );
    });

    testWidgets('renders the size editor opened from the Sheet size pill of '
        'an accepted count: Edit size on 48in x 96in with the Update key '
        '(Section 1.5; walkthrough 19.1, step 11)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      final bloc = blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.pump();
      bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(CoreDisplayArea.dependentKeyTestKey(0)));
      await tester.pump();
      await tester.pump();
      // the sheet slides up over the keypad for a second
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_edit_size_editor$suffix.png',
        ),
      );
    });

    testWidgets('renders the size editor saying "Size not added" above '
        'Length 4 [Feet] and Width 12 [Feet] after the store refused the '
        'size (rows 505 and 525; CA-1538)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      stores.writeFailure = const CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );
      await pumpCalculatorPage(tester: tester, theme: theme, stores: stores);

      blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorSheetTableAddButton,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      Finder inEditor(Finder finder) => find.descendant(
        of: find.byType(CoreValueEditorSheet),
        matching: finder,
      );
      for (final key in const ['calc_key_four', 'calc_key_feet']) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
      await tester.tap(
        inEditor(
          find.text('${AppLocalizationsEn().calculatorSizeEditorWidthField}*'),
        ),
      );
      await tester.pump();
      for (final key in const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        inEditor(find.byKey(CoreValueEditorSheet.submitErrorKey)),
        findsOneWidget,
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_add_size_refused$suffix.png',
        ),
      );
    });

    testWidgets('renders the size editor refusing Length 4 [Feet] and Width 8 '
        '[Feet] under the field: "4ft x 8ft is already in the list as 48in x '
        '96in." (row 496; CA-1630)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorSheetTableAddButton,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      Finder inEditor(Finder finder) => find.descendant(
        of: find.byType(CoreValueEditorSheet),
        matching: finder,
      );
      for (final key in const ['calc_key_four', 'calc_key_feet']) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
      await tester.tap(
        inEditor(
          find.text('${AppLocalizationsEn().calculatorSizeEditorWidthField}*'),
        ),
      );
      await tester.pump();
      for (final key in const ['calc_key_eight', 'calc_key_feet']) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        inEditor(
          find.text(
            AppLocalizationsEn().calculatorSizeEditorAlreadyListedAsError(
              '4ft x 8ft',
              '48in x 96in',
            ),
          ),
        ),
        findsOneWidget,
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_add_size_listed$suffix.png',
        ),
      );
    });

    testWidgets('renders the size editor opened from the pencil of the 48in '
        'x 96in row, titled Edit size with Length "48 Inch" and Width "96 Inch" '
        'and an Update key (Section 1.4; walkthrough 11.5; CA-1524)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));
      await tester.pump();
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.bySemanticsLabel(
          AppLocalizationsEn().calculatorSheetTableEditSemantics(
            AppLocalizationsEn().calculatorSheetTableSpokenSize(
              AppLocalizationsEn().calculatorSheetTableSpokenSide(
                48,
                '48',
                'inch',
              ),
              AppLocalizationsEn().calculatorSheetTableSpokenSide(
                96,
                '96',
                'inch',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(
          of: find.byType(CoreValueEditorSheet),
          matching: find.text(
            AppLocalizationsEn().calculatorSizeEditorEditTitle,
          ),
        ),
        findsOneWidget,
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculator_page/${size.width}x${size.height}/calculator_page_table_row_edit_size_editor$suffix.png',
        ),
      );
    });
  });
}
