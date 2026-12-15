import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../helpers/calculator_bloc_factory.dart';

void main() {
  const size = Size(390, 844);
  const sheetSize = Size(390, 1100);
  const ratio = 1.0;
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCalculatorPage({
    required WidgetTester tester,
    required ThemeData theme,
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
          calculatorBlocFactory: () => calculatorBlocForTests(stores: stores),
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

    testWidgets('renders a tape with an input chip, a result chip, a closed '
        'bracket chip and an error chip (Section 1.1, term 2.22)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await pumpCalculatorPage(tester: tester, theme: theme);

      blocOf(tester)
        ..add(const CalculatorKeySelected('Length'))
        ..add(const CalculatorDigitPressed('2'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('3'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorEqualsPressed())
        ..add(const CalculatorOperatorPressed(Operator.add))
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
          AppLocalizationsEn().calculatorKeyboardHandleSemantics,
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
        'followed by Number of sheets 5.63, with the other sizes left on '
        'the strip (Section 9; walkthrough 15.2)', (tester) async {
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
          AppLocalizationsEn().calculatorKeyboardHandleSemantics,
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

    testWidgets('renders the size editor saying "Size not added" above '
        'Length 4 [Feet] and Width 8 [Feet] after the store refused the '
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
          AppLocalizationsEn().calculatorKeyboardHandleSemantics,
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
      await tester.tap(find.bySemanticsLabel('Keyboard drag handle'));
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
